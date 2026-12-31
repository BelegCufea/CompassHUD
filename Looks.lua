-- Looks: ready-made looks for the whole compass, on the Looks tab. A look changes only how things
-- look (textures, fonts, colors, borders, backgrounds, text offsets), never size, position, field
-- of view, strata, filters or which markers are shown. Applying a look first sets every look
-- setting to its default, then the look's own values, so a look always ends up the same.
-- Try keeps a copy of the look settings before it, for Revert; "New profile" puts the look into a
-- copy of the current profile instead.
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local pairs, ipairs, type, tostring, tonumber = pairs, ipairs, type, tostring, tonumber
local table = table

local AceConfigRegistry = LibStub("AceConfigRegistry-3.0")
local LSM = LibStub("LibSharedMedia-3.0")
local pcall, math = pcall, math
local UnitClass = UnitClass
local GetClassColor = C_ClassColor and C_ClassColor.GetClassColor

------------------------------------------------------------------------------------------------
-- The look settings
------------------------------------------------------------------------------------------------

-- Every setting is sorted: part of the look (LOOK_SETTINGS, POINTER_FIELDS, the patterns in lookKeys,
-- a marker source's option with 'look') or not (OTHER_SETTINGS, OTHER_POINTER_FIELDS, a source's
-- shared and other settings). checkLookSettings warns (Debug) about a setting in neither: it stays
-- out of the looks until it is sorted. A new setting goes into one of the lists with its default.

-- Settings of the profile that are part of the look (besides CompassCustom*, the marker texts'
-- fonts and the pointer types' looks, added in lookKeys).
local LOOK_SETTINGS = {
    -- frame
    "Transparency", "Border", "BorderThickness", "BorderColor", "Background", "BackgroundColor",
    "CornerRadius", "Shadow", "ShadowSize", "ShadowColor",
    -- facing marker in the middle, arrow of a pointer staying at the edge, edge line
    "PinVisible", "PinShape", "PinPosition", "PinSize", "PinThickness", "PinOffset", "PinColor",
    "StayArrow", "StayAtlasID",
    -- "you're there" effect, the sign before the distance inside a quest's area
    "HereEffect", "HereEffectColor", "AreaDistanceGlyph", "AreaDistanceGlyphCustom",
    "Line", "LineThickness", "LinePosition", "LineColor",
    -- fade toward the edges
    "EdgeFade", "EdgeFadeStart", "EdgeFadeInner", "EdgeFadeOuter", "EdgeFadeCurve", "EdgeFadeFrame", "EdgeFadeCompass",
    "EdgeFadeLines", "EdgeFadeMarkers", "EdgeFadeGroup", "EdgeFadePointers", "EdgeFadeHeld",
    -- heading box
    "HeadingTransparency", "HeadingBorder", "HeadingBorderThickness", "HeadingBorderColor",
    "HeadingBackground", "HeadingBackgroundColor", "HeadingCornerRadius", "HeadingFont", "HeadingFontSize",
    "HeadingFontFlags", "HeadingFontColor", "HeadingFontPositionV", "HeadingFontPositionH",
    -- the font of all marker texts without a font of their own
    "PointerFontCustom", "PointerFont", "PointerFontSize", "PointerFontFlags", "PointerFontColor",
    -- party/raid markers
    "GroupTexture", "GroupZoneTexture", "GroupRotate", "GroupZoneRotate", "GroupZoneDesaturate",
    "GroupZoneTransparency",
    -- glow in quest areas: how it looks (not whether it is on, which quests, or the easing)
    "GlowSuperColor", "GlowSuperSize", "GlowSuperInset", "GlowSuperIntensity", "GlowSuperPulse",
    "GlowOtherSame", "GlowOtherColor", "GlowOtherSize", "GlowOtherInset", "GlowOtherIntensity", "GlowOtherPulse",
    -- the supertrack keybind's waypoint: square game icons round
    "POITrackWaypointRoundIcons",
}

-- A text's own font settings (<text><suffix>)
local FONT_SUFFIXES = { "CustomFont", "Font", "FontSize", "FontFlags", "FontColor" }

-- The party/raid name plates' look (<GroupPartyName|GroupRaidName><suffix>)
local GROUP_NAME_SUFFIXES = {
    "CustomFont", "Font", "FontSize", "FontFlags", "FontColor", "ClassColor",
    "Border", "BorderThickness", "BorderClass", "BorderColor",
    "Background", "BackgroundClass", "BackgroundColor", "CornerRadius",
}

-- A pointer type's look (Options.Pointers[<type>].<field>; a field only some types have, e.g.
-- Polestar's, is left alone on the others)
local POINTER_FIELDS = {
    "atlasID", "atlasAltID", "textureScale", "textureAltScale", "textureRotate", "textureAltRotate",
    "pointerOffset",
    -- Shortest Path's pin below the compass
    "pointToCompass",
    -- Polestar's arrow and the background behind its texts
    "arrowStyle", "freeRotate", "legIcons", "textBacking", "textBackingColor", "textBackingOverlap",
    -- Polestar's map pin in Polestar's look (the diamond, WaypointUI)
    "stLegIcons", "stStopColor", "stTintWaypoint",
}
for _, text in ipairs({ "distance", "tta", "quest" }) do
    for _, suffix in ipairs(FONT_SUFFIXES) do
        table.insert(POINTER_FIELDS, text .. suffix)
    end
end

-- Profile settings that are not part of the look: what is shown and when, size, position, field of
-- view, strata, filters, behaviour, speech (marker sources' settings: sourceSettingKind).
local OTHER_SETTINGS = {
    "Enabled", "Debug", "Minimap", "Compartment", "PositionX", "PositionY", "Degrees", "Interval",
    "Level", "Lock", "Scale", "HorizontalScale", "VerticalScale", "IconScale", "SizeMode", "Width",
    "Height", "SizeVersion", "Strata", "Visibility", "HideAtNPC", "HideFar", "PointerStay",
    "HereShow", "HereYards", "HereText", "HereAreaText",
    "HideTomTomAtTarget", "HidePOIAtTarget", "OtherZonePointer", "TomTomRoute", "RouteProvider",
    "WaypointUIEnabled", "PolestarHidePin", "UseMeters", "RoundDistance", "StraightArrivalTime", "PointerTitleMaxWidth",
    "PointerLongNames", "PointerLongNamesAbove",
    "HeadingEnabled", "HeadingDecimals", "HeadingTrueNorth", "HeadingScale", "HeadingWidth",
    "HeadingPosition", "HeadingStrataLevel",
    "SpeechEnabled", "SpeechTomTomArrow", "SpeechPolestar", "SpeechDistance", "SpeechOnlyShownNames",
    "SpeechDegrees", "SpeechDelay", "SpeechVoice", "SpeechRate", "SpeechVolume", "SpeechSupertracked",
    "GlowEnabled", "GlowWatched", "GlowQuestieAreas", "GlowEaseAfter", "GlowEaseTo",
    "GroupShowParty", "GroupShowRaid", "GroupPartyFullName", "GroupRaidFullName", "GroupInterval",
    "GroupShowAllZones", "GroupOffset", "GroupStay", "GroupScale", "GroupZoneOffset", "GroupZoneScale",
    "GroupPartyNameShow", "GroupPartyNameOffset", "GroupRaidNameShow", "GroupRaidNameOffset",
    "POITrackFilter", "POITrackQuestWhich", "POITrackQuestCurrentZone", "POITrackQuestIcon",
    "POITrackWholeZone", "POITrackWQFilter", "POITrackWQWholeZone", "POITrackSTRetexture", "SupertrackDegrees",
    "POITrackWorldmapTexture",
}

-- A pointer type's fields that are not part of the look
local OTHER_POINTER_FIELDS = {
    "value", "name", "enabled", "stRetexture", "worldmapTexture", "showDistance", "showTTA", "showQuest",
    "distanceOffset", "ttaOffset", "questOffset", "lookAhead", "steady",
    -- Polestar's hints (what is shown)
    "floorHint", "roamHint", "escortHint",
}

-- A marker source's settings besides its options (<prefix><name>) that are not part of the look
local SOURCE_OTHER_SETTINGS = { UseMinimapSettings = true, Supertrack = true, HideAtTarget = true }
-- The settings every marker source has (markerSourceDefaults) that are part of the look
local SOURCE_LOOK_SETTINGS = { "RoundIcons" }
local SOURCE_LOOK = {}
for _, name in ipairs(SOURCE_LOOK_SETTINGS) do SOURCE_LOOK[name] = true end

-- Whether a profile setting belongs to a marker source: "look" (its texts' fonts, an option with
-- 'look'), "other" (its other settings, its speech toggle) or nil (not a source's).
local function sourceSettingKind(key)
    for _, module in ipairs(markerModules) do
        if key == markerSpeechOption(module) then return "other" end
        -- its settings, and its own ones under another prefix (the minimap icons' MinimapIcon...)
        for _, prefix in ipairs({ module.prefix, module.settingsPrefix }) do
            if key:sub(1, #prefix) == prefix then
                local name = key:sub(#prefix + 1)
                local kind = module.optionKeys and module.optionKeys[name]
                if kind then return kind end
                if SOURCE_LOOK[name] then return "look" end
                if SOURCE_OTHER_SETTINGS[name] or markerSourceDefaults[name] ~= nil then return "other" end
                for _, text in ipairs({ "Distance", "Tta", "Title" }) do
                    for _, suffix in ipairs(FONT_SUFFIXES) do
                        if name == text .. suffix then return "look" end
                    end
                end
            end
        end
    end
end

-- All profile settings (top level) a look covers; the marker sources registered so far included.
local function lookKeys()
    local keys = {}
    for _, key in ipairs(LOOK_SETTINGS) do keys[#keys + 1] = key end
    for key in pairs(Addon.Defaults.profile) do
        if key:find("^CompassCustom") then keys[#keys + 1] = key end
    end
    for _, module in ipairs(markerModules) do
        for _, prefix in ipairs({ module.prefix, module.settingsPrefix }) do
            for _, text in ipairs({ "Distance", "Tta", "Title" }) do
                for _, suffix in ipairs(FONT_SUFFIXES) do
                    keys[#keys + 1] = prefix .. text .. suffix
                end
            end
            for _, name in ipairs(SOURCE_LOOK_SETTINGS) do
                keys[#keys + 1] = prefix .. name
            end
        end
        for name, kind in pairs(module.optionKeys or {}) do
            if kind == "look" then keys[#keys + 1] = module.prefix .. name end
        end
    end
    for _, plate in ipairs({ "GroupPartyName", "GroupRaidName" }) do
        for _, suffix in ipairs(GROUP_NAME_SUFFIXES) do
            keys[#keys + 1] = plate .. suffix
        end
    end
    return keys
end

-- The guard: a setting with a default that is neither part of the look nor listed as not, or a
-- listed one without a default (renamed, removed, misspelled), is reported (Debug, at login).
function checkLookSettings()
    local defaults = Addon.Defaults.profile
    local sorted, problems = {}, {}
    for _, key in ipairs(lookKeys()) do sorted[key] = true end
    for _, key in ipairs(OTHER_SETTINGS) do sorted[key] = true end
    for _, list in ipairs({ LOOK_SETTINGS, OTHER_SETTINGS }) do
        for _, key in ipairs(list) do
            if defaults[key] == nil then problems[#problems + 1] = key .. " (listed, no default)" end
        end
    end
    for key in pairs(defaults) do
        if key ~= "Pointers" and not sorted[key] and not sourceSettingKind(key) then
            problems[#problems + 1] = key
        end
    end
    local fields = {}
    for _, list in ipairs({ POINTER_FIELDS, OTHER_POINTER_FIELDS }) do
        for _, field in ipairs(list) do fields[field] = true end
    end
    local unsortedFields, usedFields = {}, {}
    for _, pointer in pairs(defaults.Pointers or {}) do
        for field in pairs(pointer) do
            usedFields[field] = true
            if not fields[field] then unsortedFields[field] = true end
        end
    end
    for field in pairs(unsortedFields) do problems[#problems + 1] = "Pointers.<type>." .. field end
    for field in pairs(fields) do
        if not usedFields[field] then problems[#problems + 1] = "Pointers.<type>." .. field .. " (listed, no default)" end
    end
    if #problems > 0 then
        table.sort(problems)
        Addon.DEBUG:Info("|cnRED_FONT_COLOR:Settings not sorted as look or not look (lists in Looks.lua)|r",
            table.concat(problems, ", "))
    end
end

local function copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for k, v in pairs(value) do result[k] = copy(v) end
    return result
end

-- A full copy of a setting. AceDB saves only what differs from the defaults: a color saved as
-- { a = 0 } gets r, g, b from the defaults through a metatable, which pairs() does not see. The
-- default's keys are read through the value, so the copy is complete.
local function copyResolved(value, default)
    if type(value) ~= "table" then return value end
    local result = {}
    if type(default) == "table" then
        for k in pairs(default) do result[k] = copyResolved(value[k], default[k]) end
    end
    for k, v in pairs(value) do
        result[k] = copyResolved(v, type(default) == "table" and default[k] or nil)
    end
    return result
end

-- The current look settings, for Revert.
local function takeSnapshot()
    local defaults = Addon.Defaults.profile
    local snapshot = { keys = {}, pointers = {} }
    for _, key in ipairs(lookKeys()) do
        snapshot.keys[key] = copyResolved(Options[key], defaults[key])
    end
    for typeKey, pointer in pairs(Options.Pointers) do
        local default = defaults.Pointers[typeKey] or {}
        local fields = {}
        for _, field in ipairs(POINTER_FIELDS) do fields[field] = copyResolved(pointer[field], default[field]) end
        snapshot.pointers[typeKey] = fields
    end
    return snapshot
end

local function restoreSnapshot(snapshot)
    for key, value in pairs(snapshot.keys) do
        Options[key] = copy(value)
    end
    for typeKey, fields in pairs(snapshot.pointers) do
        local pointer = Options.Pointers[typeKey]
        if pointer then
            for _, field in ipairs(POINTER_FIELDS) do pointer[field] = copy(fields[field]) end
        end
    end
end

------------------------------------------------------------------------------------------------
-- The looks
------------------------------------------------------------------------------------------------

-- Each look: id, name, desc, and what differs from the default look:
--   settings  { [profile setting] = value } of LOOK_SETTINGS / CompassCustom* / group name plates
--   text      { font, size, flags, color }: the font of all marker texts (pointers, minimap icons,
--             other sources); texts with their own custom font follow it too
--             (settings and text may be functions returning the table, called when applied)
--   pointers  a texture preset (texturePresets, Data.lua) for the pointer textures
--   pointerSettings  { [pointer type] = { [POINTER_FIELDS field] = value } } (imported looks)
--   available optional function() -> whether the look can be offered (e.g. its UI addon is loaded)
local function rgb(r, g, b, a)
    return { r = r, g = g, b = b, a = a or 1 }
end

-- The frame, heading box and party/raid name plates in one style: border (LSM name), its
-- thickness and color, background (LSM name) and its color, and the corner radius (rounded
-- corners, Rounded.lua; square when not given).
local function frameSettings(settings, border, thickness, borderColor, background, backgroundColor, radius)
    settings.Border, settings.BorderThickness, settings.BorderColor = border, thickness, borderColor
    settings.Background, settings.BackgroundColor = background, backgroundColor
    settings.HeadingBorder, settings.HeadingBorderThickness, settings.HeadingBorderColor = border, thickness, borderColor
    settings.HeadingBackground, settings.HeadingBackgroundColor = background, backgroundColor
    for _, plate in ipairs({ "GroupPartyName", "GroupRaidName" }) do
        settings[plate .. "Border"], settings[plate .. "BorderThickness"], settings[plate .. "BorderColor"] = border, thickness, borderColor
        settings[plate .. "Background"], settings[plate .. "BackgroundColor"] = background, backgroundColor
    end
    if radius then
        settings.CornerRadius, settings.HeadingCornerRadius = radius, radius
        settings.GroupPartyNameCornerRadius, settings.GroupRaidNameCornerRadius = radius, radius
    end
    return settings
end

-- The soft shadow around the compass: its size and color.
local function shadowSettings(settings, size, color)
    settings.Shadow, settings.ShadowSize, settings.ShadowColor = true, size, color
    return settings
end

-- The custom letters: main (N, E, S, W), secondary (NE, ...) and degrees, each { font, size,
-- flags, color } or false (not shown).
local function letterSettings(settings, main, secondary, degrees)
    for part, style in pairs({ Main = main, Secondary = secondary, Degrees = degrees }) do
        if style then
            settings["CompassCustom" .. part .. "Font"] = style.font
            settings["CompassCustom" .. part .. "Size"] = style.size
            settings["CompassCustom" .. part .. "Flags"] = style.flags
            settings["CompassCustom" .. part .. "Color"] = style.color
        else
            settings["CompassCustom" .. part .. "Visible"] = false
        end
    end
    return settings
end

-- An edge line: "TOP", "BOTTOM" or "BOTH", thickness, color.
local function lineSettings(settings, where, thickness, color)
    settings.Line, settings.LineThickness, settings.LinePosition, settings.LineColor = where, thickness, 0, color
    return settings
end

-- The facing marker in the middle: shape (facingMarkerShapes, Data.lua), color, edge ("TOP",
-- "BOTTOM", "BOTH"), size and, for the line shapes, thickness (the defaults when not given).
local function facingMarker(settings, shape, color, position, size, thickness)
    settings.PinShape, settings.PinColor = shape, color
    settings.PinPosition = position or "TOP"
    if size then settings.PinSize = size end
    if thickness then settings.PinThickness = thickness end
    return settings
end

-- The heading text in the same font as the letters.
local function headingFont(settings, font, size, flags, color)
    settings.HeadingFont, settings.HeadingFontSize, settings.HeadingFontFlags, settings.HeadingFontColor = font, size, flags, color
    return settings
end

-- The glow in quest areas: the color for the supertracked quest and for the other watched ones
-- (the strength is the default's), and how far it reaches into the compass (the inset, default 0:
-- a look with an edge gets some so the glow does not end in a hard cut: 6 with a border and background,
-- 10 (as deep as it is wide) for the looks without a frame).
local function glowColors(settings, super, other, inset)
    settings.GlowSuperColor = rgb(super.r, super.g, super.b, 0.8)
    settings.GlowOtherColor = rgb(other.r, other.g, other.b, 0.8)
    if inset then settings.GlowSuperInset, settings.GlowOtherInset = inset, inset end
    return settings
end

local WHITE, LIGHT_GREY, GREY =rgb(0.95, 0.95, 0.95), rgb(0.70, 0.72, 0.76), rgb(0.50, 0.52, 0.55)
local GOLD, PALE_GOLD = rgb(1, 0.82, 0), rgb(0.93, 0.85, 0.66)

-- Clean: flat and dark, thin border, white and grey letters, no degrees (modern and minimal UIs).
local function cleanSettings()
    local s = frameSettings({}, "CompassHUD Pixel", 1, rgb(0, 0, 0, 1), "Solid", rgb(0.06, 0.06, 0.07, 0.75))
    letterSettings(s,
        { font = "Arial Narrow", size = 14, flags = "OUTLINE", color = WHITE },
        { font = "Arial Narrow", size = 12, flags = "OUTLINE", color = LIGHT_GREY },
        false)
    headingFont(s, "Arial Narrow", 14, "OUTLINE", WHITE)
    facingMarker(s, "NOTCH", WHITE, "TOP", 1, 2)
    return glowColors(s, WHITE, rgb(0.55, 0.75, 0.95), 6)
end

-- Fade: no border, a dark band that fades out to both sides (the gradient), white letters.
local function fadeSettings()
    local s = frameSettings({}, "None", 1, rgb(0, 0, 0, 0), "CompassHUD gradient", rgb(0, 0, 0, 0.7))
    letterSettings(s,
        { font = "Arial Narrow", size = 15, flags = "OUTLINE", color = WHITE },
        { font = "Arial Narrow", size = 12, flags = "OUTLINE", color = LIGHT_GREY },
        { font = "Arial Narrow", size = 9, flags = "OUTLINE", color = GREY })
    headingFont(s, "Arial Narrow", 14, "OUTLINE", WHITE)
    facingMarker(s, "TRIANGLE", rgb(1, 1, 1, 0.9))
    return glowColors(s, WHITE, rgb(0.55, 0.75, 0.95), 10)
end

-- Line: no frame and no background, a thin line on top; outlined letters read on any background.
local function lineOnlySettings()
    local s = frameSettings({}, "None", 1, rgb(0, 0, 0, 0), "None", rgb(0, 0, 0, 0))
    lineSettings(s, "TOP", 1, rgb(1, 1, 1, 0.6))
    letterSettings(s,
        { font = "Arial Narrow", size = 15, flags = "OUTLINE", color = WHITE },
        { font = "Arial Narrow", size = 12, flags = "OUTLINE", color = LIGHT_GREY },
        false)
    headingFont(s, "Arial Narrow", 14, "OUTLINE", WHITE)
    -- under the line on top
    facingMarker(s, "TRIANGLE", rgb(1, 1, 1, 0.85))
    return glowColors(s, WHITE, LIGHT_GREY, 10)
end

-- Gilded: no frame, gold lines above and below a faint gradient, gold and parchment letters.
local function gildedSettings()
    local s = frameSettings({}, "None", 1, rgb(0, 0, 0, 0), "CompassHUD gradient", rgb(0, 0, 0, 0.45))
    lineSettings(s, "BOTH", 1, rgb(1, 0.82, 0, 0.8))
    letterSettings(s,
        { font = "Friz Quadrata TT", size = 13, flags = "OUTLINE", color = GOLD },
        { font = "Friz Quadrata TT", size = 11, flags = "OUTLINE", color = PALE_GOLD },
        { font = "Friz Quadrata TT", size = 8, flags = "OUTLINE", color = rgb(0.78, 0.72, 0.58) })
    headingFont(s, "Friz Quadrata TT", 14, "OUTLINE", GOLD)
    -- a small diamond on each gold line
    facingMarker(s, "DIAMOND", GOLD, "BOTH", 0.7)
    return glowColors(s, GOLD, PALE_GOLD, 10)
end

-- Night: dark glass with a cyan accent line below, cyan main letters.
local function nightSettings()
    local s = frameSettings({}, "CompassHUD Pixel", 1, rgb(0.20, 0.55, 0.65, 0.6), "Solid", rgb(0.02, 0.04, 0.07, 0.8))
    lineSettings(s, "BOTTOM", 2, rgb(0.25, 0.85, 1, 0.9))
    letterSettings(s,
        { font = "Arial Narrow", size = 14, flags = "OUTLINE", color = rgb(0.35, 0.90, 1) },
        { font = "Arial Narrow", size = 12, flags = "OUTLINE", color = rgb(0.75, 0.85, 0.90) },
        { font = "Arial Narrow", size = 9, flags = "", color = rgb(0.40, 0.55, 0.62) })
    headingFont(s, "Arial Narrow", 14, "OUTLINE", rgb(0.35, 0.90, 1))
    -- on the cyan line below
    facingMarker(s, "TRIANGLE", rgb(0.25, 0.85, 1, 0.9), "BOTTOM")
    return glowColors(s, rgb(0.25, 0.85, 1), rgb(0.45, 0.60, 1), 6)
end

-- Classic gold: the game's dialog style, gold trim and parchment tones, Friz Quadrata.
local function classicSettings()
    local s = frameSettings({}, "Blizzard Dialog Gold", 3, rgb(1, 1, 1, 1), "Blizzard Dialog Background Dark", rgb(1, 1, 1, 0.9))
    letterSettings(s,
        { font = "Friz Quadrata TT", size = 13, flags = "OUTLINE", color = rgb(1, 0.82, 0) },
        { font = "Friz Quadrata TT", size = 11, flags = "OUTLINE", color = rgb(0.93, 0.85, 0.66) },
        { font = "Friz Quadrata TT", size = 8, flags = "", color = rgb(0.78, 0.72, 0.58) })
    headingFont(s, "Friz Quadrata TT", 14, "OUTLINE", rgb(1, 0.82, 0))
    return glowColors(s, GOLD, PALE_GOLD, 6)
end

-- Forever: WoW: Forever's warm style, dark leather, copper trim and antique gold lettering.
local function foreverSettings()
    local s = frameSettings({}, "Blizzard Dialog", 3, rgb(0.85, 0.58, 0.36, 1), "Solid", rgb(0.10, 0.07, 0.05, 0.85))
    letterSettings(s,
        { font = "Morpheus", size = 15, flags = "OUTLINE", color = rgb(0.92, 0.74, 0.42) },
        { font = "Friz Quadrata TT", size = 11, flags = "OUTLINE", color = rgb(0.80, 0.56, 0.36) },
        { font = "Friz Quadrata TT", size = 8, flags = "", color = rgb(0.68, 0.58, 0.46) })
    headingFont(s, "Morpheus", 15, "OUTLINE", rgb(0.92, 0.74, 0.42))
    s.Line, s.LineThickness, s.LinePosition, s.LineColor = "BOTTOM", 1, 1, rgb(0.72, 0.45, 0.25, 0.9)
    return glowColors(s, rgb(0.92, 0.74, 0.42), rgb(0.85, 0.50, 0.28), 6)
end

-- Forever, frameless: copper lines above and below a fading leather-brown band.
local function foreverFadeSettings()
    local s = frameSettings({}, "None", 1, rgb(0, 0, 0, 0), "CompassHUD gradient", rgb(0.16, 0.10, 0.06, 0.75))
    lineSettings(s, "BOTH", 1, rgb(0.78, 0.50, 0.28, 0.9))
    letterSettings(s,
        { font = "Morpheus", size = 15, flags = "OUTLINE", color = rgb(0.92, 0.74, 0.42) },
        { font = "Friz Quadrata TT", size = 11, flags = "OUTLINE", color = rgb(0.80, 0.56, 0.36) },
        false)
    headingFont(s, "Morpheus", 15, "OUTLINE", rgb(0.92, 0.74, 0.42))
    -- a small diamond on each copper line
    facingMarker(s, "DIAMOND", rgb(0.92, 0.74, 0.42), "BOTH", 0.7)
    return glowColors(s, rgb(0.92, 0.74, 0.42), rgb(0.85, 0.50, 0.28), 10)
end

-- Fade toward the edges (Compass.lua): where it starts, opacity at the edge, curve, and whether
-- markers held at the edge fade too; everything else fades (the defaults).
local function edgeFadeSettings(settings, start, outer, curve, held)
    settings.EdgeFade, settings.EdgeFadeStart, settings.EdgeFadeOuter = true, start, outer
    settings.EdgeFadeCurve, settings.EdgeFadeHeld = curve, held
    return settings
end

-- Horizon: letters between two thin lines on a faint dark band (so it reads on light skies and
-- snow), all of it melting away to the sides; no degree numbers.
local function horizonSettings()
    local s = frameSettings({}, "None", 1, rgb(0, 0, 0, 0), "Solid", rgb(0, 0, 0, 0.4))
    lineSettings(s, "BOTH", 1, rgb(1, 1, 1, 0.85))
    letterSettings(s,
        { font = "Arial Narrow", size = 16, flags = "OUTLINE", color = WHITE },
        { font = "Arial Narrow", size = 13, flags = "OUTLINE", color = rgb(0.85, 0.87, 0.90) },
        false)
    headingFont(s, "Arial Narrow", 14, "OUTLINE", WHITE)
    glowColors(s, WHITE, rgb(0.85, 0.87, 0.90), 10)
    -- small triangles pointing in from both lines
    facingMarker(s, "TRIANGLE", WHITE, "BOTH", 0.8)
    -- markers held at the edge stay fully visible: the edge itself is faint
    return edgeFadeSettings(s, 0.3, 0.1, "SMOOTH", false)
end

-- Glass: Clean's dark band with a thin border, the whole frame fading out to the sides.
local function glassSettings()
    local s = frameSettings({}, "CompassHUD Pixel", 1, rgb(0.6, 0.65, 0.7, 0.6), "Solid", rgb(0.04, 0.05, 0.07, 0.8))
    letterSettings(s,
        { font = "Arial Narrow", size = 14, flags = "OUTLINE", color = WHITE },
        { font = "Arial Narrow", size = 12, flags = "OUTLINE", color = LIGHT_GREY },
        { font = "Arial Narrow", size = 9, flags = "", color = GREY })
    headingFont(s, "Arial Narrow", 14, "OUTLINE", WHITE)
    glowColors(s, WHITE, rgb(0.70, 0.78, 0.90), 6)
    facingMarker(s, "NOTCH", rgb(1, 1, 1, 0.9), "TOP", 1, 2)
    return edgeFadeSettings(s, 0.4, 0.2, "SMOOTH", true)
end

-- Soft: a dark panel with rounded corners and a soft shadow instead of a border, white and grey letters.
local function softSettings()
    local s = frameSettings({}, "None", 1, rgb(0, 0, 0, 0), "Solid", rgb(0.06, 0.06, 0.07, 0.8), 8)
    shadowSettings(s, 8, rgb(0, 0, 0, 0.6))
    letterSettings(s,
        { font = "Arial Narrow", size = 14, flags = "OUTLINE", color = WHITE },
        { font = "Arial Narrow", size = 12, flags = "OUTLINE", color = LIGHT_GREY },
        { font = "Arial Narrow", size = 9, flags = "", color = GREY })
    headingFont(s, "Arial Narrow", 14, "OUTLINE", WHITE)
    facingMarker(s, "NOTCH", WHITE, "TOP", 1, 2)
    return glowColors(s, WHITE, rgb(0.55, 0.75, 0.95), 6)
end

-- Gold fading: Classic gold's dialog frame and letters, fading out to the sides.
local function classicFadeSettings()
    local s = classicSettings()
    return edgeFadeSettings(s, 0.3, 0.2, "SMOOTH", true)
end

-- A font by its LibSharedMedia name, if LSM has it; else the first of the fallbacks it has.
local function knownFont(name, ...)
    if type(name) == "string" and LSM:IsValid("font", name) then return name end
    for _, fallback in ipairs({ ... }) do
        if LSM:IsValid("font", fallback) then return fallback end
    end
    return "Arial Narrow"
end

local function colorOf(c, a)
    if type(c) ~= "table" then return nil end
    return rgb(c.r or c[1] or 1, c.g or c[2] or 1, c.b or c[3] or 1, a or c.a or c[4] or 1)
end

-- ElvUI's engine with its settings, once ElvUI is set up.
local function elvUI()
    local E = type(ElvUI) == "table" and ElvUI[1]
    return E and E.db and E.db.general and E.media and E or nil
end

-- ElvUI: its pixel border and transparent backdrop, its font, accent color for the main letters.
local function elvUIStyle()
    local E = elvUI()
    local general = E.db.general
    local font = knownFont(general.font, "PT Sans Narrow", "Expressway")
    local flags = type(general.fontStyle) == "string" and general.fontStyle or "OUTLINE"
    local size = type(general.fontSize) == "number" and general.fontSize or 12
    local accent = colorOf(E.media.rgbvaluecolor) or rgb(0.09, 0.52, 0.82)
    return font, flags, size, accent
end

local function elvUISettings()
    local E = elvUI()
    local font, flags, _, accent = elvUIStyle()
    local s = frameSettings({}, "CompassHUD Pixel", 1, colorOf(E.media.bordercolor, 1) or rgb(0, 0, 0),
        "Solid", colorOf(E.media.backdropfadecolor) or rgb(0.06, 0.06, 0.06, 0.8))
    letterSettings(s,
        { font = font, size = 14, flags = flags, color = accent },
        { font = font, size = 12, flags = flags, color = rgb(0.9, 0.9, 0.9) },
        { font = font, size = 9, flags = flags, color = rgb(0.55, 0.55, 0.55) })
    headingFont(s, font, 14, flags, rgb(1, 1, 1))
    facingMarker(s, "NOTCH", accent, "TOP", 1, 2)
    return glowColors(s, accent, rgb(0.9, 0.9, 0.9), 6)
end

local function elvUIText()
    local font, flags, size = elvUIStyle()
    return { font = font, size = size, flags = flags, color = rgb(1, 1, 1) }
end

-- EllesmereUI: its dark panel with a faint light border, its font and accent color.
local function ellesmere()
    local EUI = EllesmereUI
    return type(EUI) == "table" and type(EUI.GetFontName) == "function" and EUI or nil
end

local function ellesmereStyle()
    local EUI = ellesmere()
    local ok, name = pcall(EUI.GetFontName)
    local font = knownFont(ok and name, "Expressway", "Arial Narrow")
    local flags = ""
    if type(EUI.GetFontOutlineFlag) == "function" then
        local found, flag = pcall(EUI.GetFontOutlineFlag)
        -- (its SLUG flag is its own: only the outline is kept)
        flags = found and type(flag) == "string" and flag:gsub(",?%s*SLUG", ""):gsub("^%s+", ""):gsub("%s+$", "") or ""
    end
    local accent = rgb(12 / 255, 210 / 255, 157 / 255)
    if type(EUI.GetAccentColor) == "function" then
        local found, r, g, b = pcall(EUI.GetAccentColor)
        if found and type(r) == "number" then accent = rgb(r, g, b) end
    end
    return font, flags, accent
end

-- Your class color as EllesmereUI shows it (its own colors may be changed), else the game's.
local function ellesmereClassColor()
    local _, token = UnitClass("player")
    local EUI = ellesmere()
    if token and type(EUI.GetRawClassColor) == "function" then
        local ok, c = pcall(EUI.GetRawClassColor, token)
        if ok and type(c) == "table" and type(c.r) == "number" then return rgb(c.r, c.g, c.b) end
    end
    local c = token and GetClassColor and GetClassColor(token)
    if c then return rgb(c.r, c.g, c.b) end
    return rgb(1, 1, 1)
end

-- theme: one of EllesmereUI's Appearance themes (EllesmereUI 10), nil for its default (Clean):
--   "soft"   rounded corners and a soft shadow instead of the border
--   "class"  a thin border in your class color
local function ellesmereSettings(theme)
    local EUI = ellesmere()
    local font, flags, accent = ellesmereStyle()
    local bg = EUI.DARK_BG
    local background = type(bg) == "table" and rgb(bg.r or bg[1] or 0.069, bg.g or bg[2] or 0.058, bg.b or bg[3] or 0.047, 0.8)
        or rgb(0.069, 0.058, 0.047, 0.8)
    local s
    if theme == "soft" then
        s = frameSettings({}, "None", 1, rgb(0, 0, 0, 0), "Solid", background, 8)
        shadowSettings(s, 8, rgb(0, 0, 0, 0.6))
    elseif theme == "class" then
        s = frameSettings({}, "CompassHUD Pixel", 1, ellesmereClassColor(), "Solid", background)
    else
        s = frameSettings({}, "CompassHUD Pixel", 1, colorOf(EUI.BORDER_COLOR) or rgb(1, 1, 1, 0.05), "Solid", background)
    end
    letterSettings(s,
        { font = font, size = 14, flags = flags, color = accent },
        { font = font, size = 12, flags = flags, color = rgb(0.9, 0.9, 0.9) },
        { font = font, size = 9, flags = flags, color = rgb(0.55, 0.55, 0.55) })
    headingFont(s, font, 14, flags, rgb(1, 1, 1))
    facingMarker(s, "NOTCH", accent, "TOP", 1, 2)
    return glowColors(s, accent, rgb(0.9, 0.9, 0.9), 6)
end

local function ellesmereText()
    local font, flags = ellesmereStyle()
    return { font = font, size = 12, flags = flags, color = rgb(1, 1, 1) }
end

local WHITE_TEXT = { font = "Arial Narrow", size = 12, flags = "OUTLINE", color = rgb(0.92, 0.92, 0.92) }
local GOLD_TEXT = { font = "Friz Quadrata TT", size = 12, flags = "OUTLINE", color = GOLD }
local FOREVER_TEXT = { font = "Friz Quadrata TT", size = 12, flags = "OUTLINE", color = rgb(0.95, 0.85, 0.65) }

looks = {
    {
        id = "Clean",
        name = "Clean",
        desc = "Flat and dark with a thin border, white and grey letters, no degree numbers. Fits modern and minimal interfaces.",
        settings = cleanSettings,
        text = WHITE_TEXT,
    },
    {
        id = "Fade",
        name = "Fade",
        desc = "No frame: a dark band behind the letters that fades out to both sides, white letters.",
        settings = fadeSettings,
        text = WHITE_TEXT,
    },
    {
        id = "Horizon",
        name = "Horizon",
        desc = "No frame: letters between two thin lines on a faint dark band, no degree numbers; everything on the compass fades away toward the sides.",
        settings = horizonSettings,
        text = WHITE_TEXT,
    },
    {
        id = "Glass",
        name = "Glass",
        desc = "A dark band with a thin border, white and grey letters; the whole compass fades out toward the sides.",
        settings = glassSettings,
        text = WHITE_TEXT,
    },
    {
        id = "Soft",
        name = "Soft",
        desc = "A dark panel with rounded corners and a soft shadow instead of a border, white and grey letters.",
        settings = softSettings,
        text = WHITE_TEXT,
    },
    {
        id = "Line",
        name = "Line",
        desc = "No frame and no background, just a thin line on top and outlined white letters, no degree numbers.",
        settings = lineOnlySettings,
        text = WHITE_TEXT,
    },
    {
        id = "Night",
        name = "Night",
        desc = "Dark glass with a cyan line below, cyan main letters.",
        settings = nightSettings,
        text = { font = "Arial Narrow", size = 12, flags = "OUTLINE", color = rgb(0.80, 0.92, 0.96) },
    },
    {
        id = "Classic",
        name = "Classic gold",
        desc = "The game's own dialog style: gold trim, dark background, gold and parchment letters in Friz Quadrata.",
        settings = classicSettings,
        text = GOLD_TEXT,
    },
    {
        id = "ClassicFade",
        name = "Classic gold, fading",
        desc = "Classic gold's frame and letters, fading out toward the sides.",
        settings = classicFadeSettings,
        text = GOLD_TEXT,
    },
    {
        id = "Gilded",
        name = "Gilded",
        desc = "No frame: gold lines above and below a faint fading band, gold and parchment letters.",
        settings = gildedSettings,
        text = GOLD_TEXT,
    },
    {
        id = "Forever",
        name = "Forever",
        desc = "In the style of WoW: Forever: dark leather, copper trim and antique gold lettering.",
        settings = foreverSettings,
        text = FOREVER_TEXT,
    },
    {
        id = "ForeverFade",
        name = "Forever, no frame",
        desc = "Forever's colors without a frame: copper lines above and below a fading leather-brown band.",
        settings = foreverFadeSettings,
        text = FOREVER_TEXT,
    },
    {
        id = "ElvUI",
        name = "ElvUI",
        desc = "Matches your ElvUI: its pixel border and transparent backdrop, its font and accent color. Read from ElvUI when you apply it, so try it again after changing ElvUI's colors.",
        available = function() return elvUI() ~= nil end,
        settings = elvUISettings,
        text = elvUIText,
    },
    {
        id = "EllesmereUI",
        name = "EllesmereUI",
        desc = "Matches EllesmereUI's default Clean theme: its dark, square panel with a thin border, its font and accent color. Read from EllesmereUI when you apply it, so try it again after changing its font or accent color.",
        available = function() return ellesmere() ~= nil end,
        settings = function() return ellesmereSettings() end,
        text = ellesmereText,
    },
    {
        id = "EllesmereUISoft",
        name = "EllesmereUI Soft",
        desc = "Matches EllesmereUI's Soft theme: its dark panel with rounded corners and a soft shadow, its font and accent color. Read from EllesmereUI when you apply it, so try it again after changing its theme.",
        available = function() return ellesmere() ~= nil end,
        settings = function() return ellesmereSettings("soft") end,
        text = ellesmereText,
    },
    {
        id = "EllesmereUIClass",
        name = "EllesmereUI Class",
        desc = "Matches EllesmereUI's Class theme: its dark panel with a thin border in your class color, its font and accent color. The class color is the one of the character you apply it on.",
        available = function() return ellesmere() ~= nil end,
        settings = function() return ellesmereSettings("class") end,
        text = ellesmereText,
    },
    {
        id = "Original",
        name = "Original",
        desc = "CompassHUD's look on a fresh install: gold border, gold and cyan letters. Also undoes all your own look changes.",
    },
}

-- Puts a look into the current profile: every look setting to its default, then the look's own.
function applyLook(look)
    local defaults = Addon.Defaults.profile
    for _, key in ipairs(lookKeys()) do
        Options[key] = copy(defaults[key])
    end
    for typeKey, pointer in pairs(Options.Pointers) do
        local default = defaults.Pointers[typeKey]
        if default then
            for _, field in ipairs(POINTER_FIELDS) do pointer[field] = copy(default[field]) end
        end
    end
    -- (a function: values read when applied, e.g. a UI addon's current font and colors)
    local settings, text = look.settings, look.text
    if type(settings) == "function" then settings = settings() end
    if type(text) == "function" then text = text() end
    for key, value in pairs(settings or {}) do
        Options[key] = copy(value)
    end
    if text then
        Options.PointerFontCustom = true
        Options.PointerFont = text.font or Options.PointerFont
        Options.PointerFontSize = text.size or Options.PointerFontSize
        Options.PointerFontFlags = text.flags or Options.PointerFontFlags
        Options.PointerFontColor = copy(text.color or Options.PointerFontColor)
    end
    if look.pointers then
        applyTexturePreset(look.pointers, true)
    end
    -- single pointer type fields (an imported look)
    for typeKey, fields in pairs(look.pointerSettings or {}) do
        local pointer = Options.Pointers[typeKey]
        if pointer then
            for field, value in pairs(fields) do pointer[field] = copy(value) end
        end
    end
    Addon:UpdateHUDSettings()
end

------------------------------------------------------------------------------------------------
-- Try, Keep, Revert, New profile
------------------------------------------------------------------------------------------------

-- The look being tried: { look, snapshot (the look settings before the first Try) }
local lookTry

local function refreshOptions()
    AceConfigRegistry:NotifyChange(Addon.CONST.METADATA.NAME)
end

-- A snapshot as text (keys sorted), to tell whether the look settings changed.
local function serialize(value)
    if type(value) ~= "table" then return tostring(value) end
    local keys = {}
    for k in pairs(value) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local parts = {}
    for _, k in ipairs(keys) do parts[#parts + 1] = tostring(k) .. "=" .. serialize(value[k]) end
    return "{" .. table.concat(parts, ",") .. "}"
end

-- The strip could be a picture instead of letters (UseCustomCompass off, up to 2.6.3): a profile that used
-- it gets the default letters, and so does its own look kept for "Restore" (migrateProfile).
function dropCompassPicture()
    local function toLetters(settings)
        if settings.UseCustomCompass == false then
            for key, value in pairs(Addon.Defaults.profile) do
                if key:find("^CompassCustom") then settings[key] = copy(value) end
            end
        end
        settings.UseCustomCompass, settings.CompassTextureTexture = nil, nil
    end
    toLetters(Options)
    if Options.LookBackup then toLetters(Options.LookBackup.keys) end
    -- without the two settings, or a kept look would count as changed and replace the player's own one
    if Options.LookKept then
        Options.LookKept = Options.LookKept:gsub(",UseCustomCompass=%a+", ""):gsub(",CompassTextureTexture=[^,}]*", "")
    end
end

local function tryLook(look)
    if not lookTry then
        local snapshot = takeSnapshot()
        -- the player's own look, kept in the profile (Restore my own look), also after Keep and
        -- /reload; not replaced while the compass still has a kept look unchanged (LookKept)
        if not (Options.LookBackup and Options.LookKept == serialize(snapshot)) then
            Options.LookBackup = snapshot
        end
        -- trying another look keeps the settings from before the first one, for Revert
        lookTry = { snapshot = snapshot }
    end
    lookTry.look = look
    applyLook(look)
    refreshOptions()
end

local function keepLook()
    lookTry = nil
    Options.LookKept = serialize(takeSnapshot())
    refreshOptions()
end

-- Back to the look from before the first look was tried in this profile.
local function restoreOwnLook()
    if not Options.LookBackup then return end
    lookTry = nil
    restoreSnapshot(Options.LookBackup)
    Options.LookKept = nil
    Addon:UpdateHUDSettings()
    refreshOptions()
end

local function revertLook()
    if lookTry then
        restoreSnapshot(lookTry.snapshot)
        lookTry = nil
        Addon:UpdateHUDSettings()
    end
    refreshOptions()
end

-- Another profile chosen (or copied, reset): a look being tried belongs to the previous one.
function dropLookTry()
    lookTry = nil
end

------------------------------------------------------------------------------------------------
-- Sharing a look as text: only the look settings that differ from the Original look, serialized
-- (AceSerializer), compressed and made printable (LibDeflate), after a versioned prefix. Importing
-- never runs anything from the text: only known look settings with the default's type are taken.
------------------------------------------------------------------------------------------------

local AceSerializer = LibStub("AceSerializer-3.0")
local LibDeflate = LibStub("LibDeflate")

-- The format's version: raised only when a look setting is renamed, removed or changes its meaning,
-- with a conversion from the version before in LOOK_CONVERSIONS. A setting added to the look needs
-- neither: an older look text lacks it (the default is used), an older CompassHUD skips it.
local LOOK_FORMAT = 2
local SHARE_PREFIX = "CompassHUD-Look:" .. LOOK_FORMAT .. ":"
-- [version] = function(data) turning a look text's data { s = settings, p = pointer fields } of that
-- version into the next one's
local LOOK_CONVERSIONS = {
    -- the strip was a picture (UseCustomCompass off) or letters; now always letters
    [1] = function(data)
        if data.s.UseCustomCompass == false then
            for key in pairs(data.s) do
                if type(key) == "string" and key:find("^CompassCustom") then data.s[key] = nil end
            end
        end
        data.s.UseCustomCompass, data.s.CompassTextureTexture = nil, nil
    end,
}
local MAX_SHARE_LENGTH = 20000 -- characters of pasted text
local MAX_STRING_SETTING = 300 -- characters of one text setting (font names, texture paths)

local function same(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do if not same(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

-- The current look as text.
local function exportLook()
    local defaults = Addon.Defaults.profile
    local data = { s = {}, p = {} }
    for _, key in ipairs(lookKeys()) do
        local value = copyResolved(Options[key], defaults[key])
        if not same(value, defaults[key]) then data.s[key] = value end
    end
    for typeKey, pointer in pairs(Options.Pointers) do
        local default = defaults.Pointers[typeKey]
        if default then
            for _, field in ipairs(POINTER_FIELDS) do
                local value = copyResolved(pointer[field], default[field])
                if not same(value, default[field]) then
                    data.p[typeKey] = data.p[typeKey] or {}
                    data.p[typeKey][field] = value
                end
            end
        end
    end
    local compressed = LibDeflate:CompressDeflate(AceSerializer:Serialize(data), { level = 9 })
    return SHARE_PREFIX .. LibDeflate:EncodeForPrint(compressed)
end

-- An imported value, if it has the default's kind: a number, a short text, true/false, or a
-- color { r, g, b, a } of numbers; else nil.
local function checkedValue(value, default)
    local kind = type(default)
    if type(value) ~= kind then return nil end
    if kind == "number" then
        return (value == value and value > -1e6 and value < 1e6) and value or nil
    elseif kind == "string" then
        return #value <= MAX_STRING_SETTING and value or nil
    elseif kind == "boolean" then
        return value
    elseif kind == "table" then
        local color = {}
        for _, c in ipairs({ "r", "g", "b", "a" }) do
            local part = value[c]
            if type(part) ~= "number" or part ~= part or part < 0 or part > 1 then return nil end
            color[c] = part
        end
        return color
    end
end

-- A look from shared text, or nil and why not.
local function importLook(text)
    if type(text) ~= "string" then return nil, "Paste a look first." end
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    if #text > MAX_SHARE_LENGTH then return nil, "That text is far too long for a look." end
    local version, body = text:match("^CompassHUD%-Look:(%d+):(.*)$")
    version = tonumber(version)
    if not version then
        return nil, "That is not a CompassHUD look: it should start with " .. SHARE_PREFIX
    end
    if version > LOOK_FORMAT then
        return nil, "That look was made with a newer CompassHUD: update CompassHUD to import it."
    end
    local decoded = LibDeflate:DecodeForPrint(body)
    local inflated = decoded and LibDeflate:DecompressDeflate(decoded)
    local ok, data
    if inflated then ok, data = AceSerializer:Deserialize(inflated) end
    if not (ok and type(data) == "table") then
        return nil, "The look text is damaged or incomplete: copy it again, all of it."
    end
    -- an older look text: its settings as they are named and meant now
    for from = version, LOOK_FORMAT - 1 do
        local convert = LOOK_CONVERSIONS[from]
        if convert then
            data.s = type(data.s) == "table" and data.s or {}
            data.p = type(data.p) == "table" and data.p or {}
            convert(data)
        end
    end
    local defaults = Addon.Defaults.profile
    local allowed = {}
    for _, key in ipairs(lookKeys()) do allowed[key] = true end
    local settings, pointerSettings, count = {}, {}, 0
    for key, value in pairs(type(data.s) == "table" and data.s or {}) do
        local checked = allowed[key] and checkedValue(value, defaults[key])
        if checked ~= nil then
            settings[key] = checked
            count = count + 1
        end
    end
    local pointerField = {}
    for _, field in ipairs(POINTER_FIELDS) do pointerField[field] = true end
    for typeKey, fields in pairs(type(data.p) == "table" and data.p or {}) do
        local default = defaults.Pointers[typeKey]
        if default and type(fields) == "table" then
            for field, value in pairs(fields) do
                local checked = pointerField[field] and checkedValue(value, default[field])
                if checked ~= nil then
                    pointerSettings[typeKey] = pointerSettings[typeKey] or {}
                    pointerSettings[typeKey][field] = checked
                    count = count + 1
                end
            end
        end
    end
    return { id = "Imported", name = "Imported look", settings = settings, pointerSettings = pointerSettings }, count
end

local importedLook -- the look imported last ("Your own look" shows Keep/Revert while it is tried)

-- The export and import windows: a movable window with a large text box (AceGUI).
local AceGUI = LibStub("AceGUI-3.0")
local shareWindow

local function closeShareWindow()
    if shareWindow then
        -- (OnClose releases it)
        shareWindow:Hide()
    end
end

local function openShareWindow(title, status)
    closeShareWindow()
    local window = AceGUI:Create("Frame")
    window:SetTitle(title)
    window:SetStatusText(status)
    window:SetLayout("Fill")
    window:SetWidth(520)
    window:SetHeight(300)
    window:EnableResize(false)
    local box = AceGUI:Create("MultiLineEditBox")
    box:SetLabel("")
    window:AddChild(box)
    window:SetCallback("OnClose", function(widget)
        if shareWindow == widget then shareWindow = nil end
        -- AceGUI reuses its widgets (also for other addons): give the button its own label back
        box.button:SetText(ACCEPT)
        AceGUI:Release(widget)
    end)
    shareWindow = window
    return window, box
end

-- Your current look as text, selected for copying.
local function showExportWindow()
    local text = exportLook()
    local _, box = openShareWindow("CompassHUD: your look", "Ctrl+C to copy, then share or keep it. Only the look, never size, position or what the compass shows.")
    box:DisableButton(true)
    box:SetText(text)
    -- whatever is typed into it, the box keeps showing the look
    box:SetCallback("OnTextChanged", function(widget) widget:SetText(text); widget:HighlightText() end)
    box:SetFocus()
    box:HighlightText()
end

-- A box to paste a shared look into; Try tries it like the other looks.
local function showImportWindow()
    local window, box = openShareWindow("CompassHUD: use a shared look", "Paste a look (Ctrl+V), then Try.")
    box.button:SetText("Try")
    box:DisableButton(false)
    box:SetCallback("OnEnterPressed", function(_, _, text)
        local look, result = importLook(text)
        if not look then
            window:SetStatusText("|cnRED_FONT_COLOR:" .. result .. "|r")
            return
        end
        importedLook = look
        closeShareWindow()
        tryLook(look)
    end)
    box:SetFocus()
end

------------------------------------------------------------------------------------------------
-- Preview background: a plain area behind the compass and its texts, to judge a look on light,
-- dark or busy surroundings. Only for this session (not saved); Off or /reload removes it.
------------------------------------------------------------------------------------------------

local PREVIEW_BACKGROUNDS = {
    Off    = { name = "Off" },
    Snow   = { name = "Snow (light)", color = { 0.92, 0.94, 0.97 } },
    Sand   = { name = "Sand", color = { 0.80, 0.68, 0.45 } },
    Sky    = { name = "Sky", color = { 0.45, 0.65, 0.85 } },
    Grass  = { name = "Grass", color = { 0.30, 0.45, 0.20 } },
    Stone  = { name = "Stone (mid grey)", color = { 0.45, 0.45, 0.45 } },
    Night  = { name = "Night (dark)", color = { 0.04, 0.05, 0.08 } },
    Marble = { name = "Marble (light texture)", texture = [[Interface\FrameGeneral\UI-Background-Marble]] },
    Rock   = { name = "Rock (dark texture)", texture = [[Interface\FrameGeneral\UI-Background-Rock]] },
}
local PREVIEW_ORDER = { "Off", "Snow", "Sand", "Sky", "Grass", "Stone", "Night", "Marble", "Rock" }

local previewFrame
local previewChoice = "Off"

local function setPreviewBackground(key)
    local background = PREVIEW_BACKGROUNDS[key]
    previewChoice = background and key or "Off"
    if previewChoice == "Off" then
        if previewFrame then previewFrame:Hide() end
        return
    end
    if not previewFrame then
        previewFrame = CreateFrame("Frame", nil, UIParent)
        previewFrame.texture = previewFrame:CreateTexture(nil, "BACKGROUND")
        previewFrame.texture:SetAllPoints()
    end
    -- below the compass, around it and under the marker texts (above) and pointer texts (below);
    -- also below the quest-area glow (one level below the compass) and the shadow (two levels)
    previewFrame:SetFrameStrata(HUD:GetFrameStrata())
    previewFrame:SetFrameLevel(math.max(HUD:GetFrameLevel() - 3, 0))
    previewFrame:ClearAllPoints()
    previewFrame:SetPoint("TOPLEFT", HUD, "TOPLEFT", -40, 90)
    previewFrame:SetPoint("BOTTOMRIGHT", HUD, "BOTTOMRIGHT", 40, -90)
    local texture = previewFrame.texture
    if background.texture then
        texture:SetTexture(background.texture, "REPEAT", "REPEAT")
        texture:SetHorizTile(true)
        texture:SetVertTile(true)
        texture:SetVertexColor(1, 1, 1, 1)
    else
        local c = background.color
        texture:SetColorTexture(c[1], c[2], c[3], 1)
    end
    previewFrame:Show()
end

------------------------------------------------------------------------------------------------
-- Sample markers (with Debug on, for the looks' pictures): the compass frozen at a fixed heading,
-- the real markers and pointers hidden, and fixed sample pointers and markers drawn with the
-- current look, so every look's picture shows the same. Only for this session; updateHUD
-- (CompassHUD.lua) calls drawLookSamples instead of the marker updates while lookSamples is on.
------------------------------------------------------------------------------------------------

lookSamples = false

-- The heading the samples show: off north and between the 15 and 30 degree numbers, so no letter
-- or number covers the facing marker in the middle. LOOK_SAMPLE_FACING is the game's facing for
-- it (radians counterclockwise from north, see updateHeading).
local LOOK_SAMPLE_HEADING = 22
LOOK_SAMPLE_FACING = math.rad(360 - LOOK_SAMPLE_HEADING)

-- angle from the facing (radians; the sign as for real markers), icon, texts; the arrival times
-- as on a ground mount (14 yards a second)
local SAMPLE_MARKERS = {
    { angle = 0.45, texture = [[Interface\Minimap\Tracking\Innkeeper]], name = "Innkeeper Firebrew", distance = "235.6", time = "0:16" },
    { angle = -0.30, texture = [[Interface\Minimap\Tracking\FlightMaster]], name = "Flight Master", distance = "1,120", time = "1:20" },
}
-- supertracker pointers: the tracked quest in view, and TomTom's crazy arrow pointer for a
-- waypoint outside the field of view, held at the left edge (held = its side, with "Pointers
-- stay on the compass"). The arrow pointer's default texture is the game's own green arrow, so it
-- shows without TomTom.
local SAMPLE_POINTERS = {
    { type = questPointerIdent .. Enum.QuestClassification.Normal, angle = -0.2, distance = "1,460", time = "1:44", name = "Shimmer Stout" },
    { type = questPointerIdent .. tomTom, held = -1, distance = "2,051", time = "2:26", name = "Hidden cave" },
}

-- the sample markers are styled like minimap icons (the shared POITrack settings or their own)
local sampleModule = { prefix = "POITrack", settingsPrefix = "MinimapIcon", framePool = {} }
local sampleFrames

local function createSampleFrames()
    local frames = { markers = {} }
    for i in ipairs(SAMPLE_MARKERS) do
        local frame = acquireMarkerFrame(sampleModule)
        -- its texts are set here, not from a position
        frame:SetScript("OnUpdate", nil)
        frames.markers[i] = frame
    end
    frames.pointers = {}
    for i in ipairs(SAMPLE_POINTERS) do
        local pointer = CreateFrame("Frame", nil, HUD)
        pointer.texture = pointer:CreateTexture(nil, "ARTWORK")
        pointer.texture:SetAllPoints()
        -- the arrow beside a pointer held at the edge (as createQuestPointer, Supertracker.lua)
        pointer.arrowTexture = pointer:CreateTexture(nil, "BACKGROUND")
        for _, text in ipairs({ "DistanceText", "TimeText", "QuestText" }) do
            pointer[text] = pointer:CreateFontString(nil, "BACKGROUND", "GameFontNormal")
            pointer[text]:SetJustifyV("TOP")
            pointer[text]:SetSize(0, 16)
        end
        frames.pointers[i] = pointer
    end
    return frames
end

-- A sample pointer, like a supertracked target (updatePointerFrame and setSupertrackerPointers,
-- Supertracker.lua): below the strip, or above it (a negative pointer offset, as TomTom's arrow
-- pointer by default) with the texts above and a rotating texture turned to point down at the
-- compass; held at the edge when the sample says so.
local function drawSamplePointer(pointer, sample, scale)
    local options = Options.Pointers[sample.type]
    if not (options and options.enabled) then
        pointer:Hide()
        return
    end
    local size = iconSize * options.textureScale * 1.5
    local y = options.pointerOffset * textureHeight * -1
    local above = y > 0
    local rotates = options.textureRotate == 1
    pointer:SetSize(size, size)
    setPointerAtlas(pointer.texture, options.atlasID, sample.type)
    if above and rotates then
        pointer.texture:SetTexCoord(0, 1, 1, 0)
    else
        pointer.texture:SetTexCoord(0, 1, 0, 1)
    end
    setPointerFont(pointer.DistanceText, scale, options.distanceCustomFont, options.distanceFont, options.distanceFontSize, options.distanceFontFlags, options.distanceFontColor)
    setPointerFont(pointer.TimeText, scale, options.ttaCustomFont, options.ttaFont, options.ttaFontSize, options.ttaFontFlags, options.ttaFontColor)
    setPointerFont(pointer.QuestText, scale, options.questCustomFont, options.questFont, options.questFontSize, options.questFontFlags, options.questFontColor)
    pointer.DistanceText:SetText(sample.distance)
    pointer.TimeText:SetText(sample.time)
    pointer.QuestText:SetText(sample.name)
    stackTexts(pointer, pointer.QuestText, above, POINTER_TEXT_GAPS, options.showDistance, options.showTTA,
        options.showQuest, options.distanceOffset, options.ttaOffset, options.questOffset)
    pointer.DistanceText:SetShown(options.showDistance)
    pointer.TimeText:SetShown(options.showTTA)
    pointer.QuestText:SetShown(options.showQuest)

    local arrowShow, rotation = false, 0
    pointer:ClearAllPoints()
    if sample.held then
        if not Options.PointerStay then
            pointer:Hide()
            return
        end
        local side = sample.held
        if rotates then
            -- a rotating texture turns sideways toward the target instead of the arrow
            rotation = math.pi / 2 * side * (above and 1 or -1)
        elseif Options.StayArrow then
            -- (the texture fills the pointer, which may not be laid out yet)
            pointer.arrowTexture:SetAtlas(Options.StayAtlasID)
            pointer.arrowTexture:ClearAllPoints()
            pointer.arrowTexture:SetPoint("CENTER", pointer, "CENTER", side * (size * 0.75 + 3), 0)
            pointer.arrowTexture:SetSize(size, size)
            pointer.arrowTexture:SetScale(0.75)
            pointer.arrowTexture:SetRotation(math.pi / 2 * side * -1)
            arrowShow = true
        end
        pointer:SetPoint("CENTER", HUD, "CENTER", texturePosition() * side * math.rad(Options.Degrees) / 2, y)
        pointer:SetAlpha(edgeFadeHeld("EdgeFadePointers"))
    else
        pointer:SetPoint("CENTER", HUD, "CENTER", texturePosition() * sample.angle, y)
        pointer:SetAlpha(edgeFade("EdgeFadePointers", sample.angle))
    end
    pointer.arrowTexture:SetShown(arrowShow)
    pointer.texture:SetRotation(rotation)
    pointer:Show()
end

-- Draws the samples with the current look (called on every HUD update while lookSamples is on).
function drawLookSamples()
    sampleFrames = sampleFrames or createSampleFrames()
    local scale = Options.Scale * Options.IconScale
    local offset = markerSetting(sampleModule, "Offset")
    for i, sample in ipairs(SAMPLE_MARKERS) do
        local frame = sampleFrames.markers[i]
        local node = { frame = frame, name = sample.name }
        frame.texture:SetTexture(sample.texture)
        frame.texture:SetTexCoord(0, 1, 0, 1)
        frame.texture:SetVertexColor(1, 1, 1, 1)
        styleMarkerNode(sampleModule, node)
        frame.DistanceText:SetText(sample.distance)
        frame.TimeText:SetText(sample.time)
        frame.DistanceText:SetShown(markerSetting(sampleModule, "ShowDistance"))
        frame.TimeText:SetShown(markerSetting(sampleModule, "ShowTTA"))
        showTextLines(frame.Title, markerSetting(sampleModule, "ShowTitle"))
        frame:SetAlpha(edgeFade("EdgeFadeMarkers", sample.angle))
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", HUD, "CENTER", texturePosition() * sample.angle, offset)
        frame:Show()
    end

    for i, sample in ipairs(SAMPLE_POINTERS) do
        drawSamplePointer(sampleFrames.pointers[i], sample, scale)
    end

    if HUD.heading and HUD.heading.text then
        HUD.heading.text:SetText(LOOK_SAMPLE_HEADING)
    end
end

local function setLookSamples(on)
    lookSamples = on and true or false
    if lookSamples then
        -- hide the real markers and pointers (they are not updated while the samples show; their
        -- own updates show them again afterwards)
        for _, child in ipairs({ HUD:GetChildren() }) do
            if child ~= HUD.compassCustom and child ~= HUD.heading then
                child:Hide()
            end
        end
    elseif sampleFrames then
        for _, frame in ipairs(sampleFrames.markers) do frame:Hide() end
        for _, pointer in ipairs(sampleFrames.pointers) do pointer:Hide() end
    end
    updateHUD(true)
end

------------------------------------------------------------------------------------------------
-- The Looks tab: a row per look with Try; while it is being tried, Keep and Revert in its row.
------------------------------------------------------------------------------------------------

local function trying(look)
    return lookTry ~= nil and lookTry.look == look
end

local looksArgs = {
    LooksDesc = {
        type = "description",
        order = 1,
        name = "|cnACCOUNT_WIDE_FONT_COLOR:Ready-made looks for the whole compass: frame, letters, fonts, colors and pointer icons. They don't change its size, position or what it shows. Try one: it is shown on the compass right away, then Keep it or Revert to the look you had. Tweak it further in the other tabs.|r\n",
        fontSize = "medium",
    },
    PreviewBackground = {
        type = "select",
        order = 2,
        name = "Preview background",
        desc = "A plain background behind the compass and its texts, to see how a look reads on light, dark or busy surroundings. Only while you choose looks: it is not saved and goes away with Off or /reload.",
        values = function()
            local values = {}
            for key, background in pairs(PREVIEW_BACKGROUNDS) do values[key] = background.name end
            return values
        end,
        sorting = PREVIEW_ORDER,
        get = function() return previewChoice end,
        set = function(_, key) setPreviewBackground(key) end,
    },
    -- for the looks' pictures: the same compass and markers for every look, anywhere
    SampleMarkers = {
        type = "toggle",
        order = 3,
        name = "Sample markers",
        desc = "(Debug) The compass faces north and shows a fixed sample pointer and markers instead of the real ones, styled with the current look. For pictures of the looks; not saved, Off or /reload brings the real ones back.",
        hidden = function() return not Options.Debug end,
        get = function() return lookSamples end,
        set = function(_, value) setLookSamples(value) end,
    },
    -- the player's own look: Restore (saved when a look was first tried in this profile), and
    -- sharing it as text (Export) or using a shared one (Import)
    OwnLook = {
        type = "group",
        order = 5,
        inline = true,
        name = function()
            return trying(importedLook) and "Your own look  |cnGREEN_FONT_COLOR:(trying a shared look)|r" or "Your own look"
        end,
        args = {
            Desc = {
                type = "description",
                order = 1,
                name = "Restore brings back the look you had before you first tried one here, also after you kept another. Export shows your current look as text to share or keep; Import tries a look someone shared.",
                fontSize = "medium",
            },
            Restore = {
                type = "execute",
                order = 2,
                name = "Restore",
                func = restoreOwnLook,
                hidden = function() return not Options.LookBackup or trying(importedLook) end,
            },
            Keep = {
                type = "execute",
                order = 3,
                name = "Keep",
                desc = "Keep the shared look.",
                func = keepLook,
                hidden = function() return not trying(importedLook) end,
            },
            Revert = {
                type = "execute",
                order = 4,
                name = "Revert",
                desc = "Go back to the look you had before trying.",
                func = revertLook,
                hidden = function() return not trying(importedLook) end,
            },
            Export = {
                type = "execute",
                order = 5,
                name = "Export",
                desc = "Your current look as text, to copy and share or keep.",
                func = showExportWindow,
            },
            Import = {
                type = "execute",
                order = 6,
                name = "Import",
                desc = "Paste a look someone shared and try it.",
                func = showImportWindow,
            },
        },
    },
}

for index, look in ipairs(looks) do
    looksArgs["Look" .. look.id] = {
        type = "group",
        order = 10 + index,
        inline = true,
        name = function() return trying(look) and (look.name .. "  |cnGREEN_FONT_COLOR:(trying)|r") or look.name end,
        hidden = look.available and function() return not look.available() end,
        args = {
            -- Media\Looks\<id>.tga: the compass with sample markers on the Sky preview background
            -- (made from docs/looks/<id>.png, see TODO.md); a look without one sets picture = false
            Picture = look.picture ~= false and {
                type = "description",
                order = 0.5,
                name = "",
                image = [[Interface\AddOns\]] .. ADDON_NAME .. [[\Media\Looks\]] .. look.id,
                imageWidth = 384,
                imageHeight = 96,
                width = "full",
            } or nil,
            Desc = {
                type = "description",
                order = 1,
                name = look.desc,
                fontSize = "medium",
            },
            Try = {
                type = "execute",
                order = 2,
                name = "Try",
                desc = "Show this look on the compass now; then Keep or Revert here.",
                func = function() tryLook(look) end,
                hidden = function() return trying(look) end,
            },
            Keep = {
                type = "execute",
                order = 3,
                name = "Keep",
                desc = "Keep this look.",
                func = keepLook,
                hidden = function() return not trying(look) end,
            },
            Revert = {
                type = "execute",
                order = 4,
                name = "Revert",
                desc = "Go back to the look you had before trying.",
                func = revertLook,
                hidden = function() return not trying(look) end,
            },
        },
    }
end

Addon.Options.args.Tabs.args.Looks = {
    type = "group",
    order = 15,
    name = "Looks",
    args = looksArgs,
}
