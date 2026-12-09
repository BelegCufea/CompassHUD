-- Shared state, constants, pointer texture lists and texture presets.
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local math, string = math, string

-- "You're there" (Markers/Supertracker.lua): the ring of its effect, and the signs that can stand
-- before a quest pointer's distance inside the quest's area (Options.AreaDistanceGlyph). There the
-- distance is to the quest's place in the middle of the area, outside it is to the edge.
-- A sign is a texture (Media/Glyph*.tga, drawn in the text's color) or text (UTF-8 written as
-- byte escapes, so the files stay ASCII). "CUSTOM" is Options.AreaDistanceGlyphCustom.
HERE_RING_TEXTURE = [[Interface\Addons\]] .. ADDON_NAME .. [[\Media\HereRing]]
local GLYPH_PATH = [[Interface\Addons\]] .. ADDON_NAME .. [[\Media\Glyph]]
areaDistanceGlyphs = {
    RING      = { name = "Ring", texture = GLYPH_PATH .. "Ring" },
    TARGET    = { name = "Target", texture = GLYPH_PATH .. "Target" },
    CROSSHAIR = { name = "Crosshair", texture = GLYPH_PATH .. "Crosshair" },
    CIRCLE    = { name = "Circle", texture = GLYPH_PATH .. "Circle" },
    DIAMOND   = { name = "Diamond", texture = GLYPH_PATH .. "Diamond" },
    TILDE     = { name = "Tilde", text = "~" },
    ARROWS    = { name = "Arrows", text = "\194\187" },     -- right-pointing double angle quotation mark
    MIDDOT    = { name = "Middle dot", text = "\194\183" }, -- middle dot
    PLUSMINUS = { name = "Plus-minus", text = "\194\177" }, -- plus-minus sign
    DEGREE    = { name = "Degree", text = "\194\176" },     -- degree sign
    AT        = { name = "At", text = "@" },
    ASTERISK  = { name = "Asterisk", text = "*" },
    CUSTOM    = { name = "Custom" },
    NONE      = { name = "None" },
}
areaDistanceGlyphOrder = { "TARGET", "RING", "CROSSHAIR", "CIRCLE", "DIAMOND", "TILDE", "ARROWS", "MIDDOT",
    "PLUSMINUS", "DEGREE", "AT", "ASTERISK", "CUSTOM", "NONE" }

-- The sign as text for a font string, a texture in the given color (0-1); "" for none.
function areaDistanceGlyphText(key, r, g, b)
    local glyph = areaDistanceGlyphs[key]
    if not glyph then return "" end
    if glyph.texture then
        return string.format("|T%s:0:0:0:0:64:64:0:64:0:64:%d:%d:%d|t", glyph.texture,
            math.floor((r or 1) * 255 + 0.5), math.floor((g or 1) * 255 + 0.5), math.floor((b or 1) * 255 + 0.5))
    end
    if key == "CUSTOM" then return Options.AreaDistanceGlyphCustom or "" end
    return glyph.text or ""
end

-- The facing marker in the middle of the compass (Options.PinShape, drawn in Compass.lua
-- layoutFacingMarker). Each shape is drawn for the top edge, pointing down into the compass, and
-- turned around for the bottom edge. width/height: share of the compass height (times PinSize);
-- out: share of its height above the edge; line: as wide as PinThickness; full: the whole height.
-- The Media/Facing*.tga shapes are white, so they take the color fully; the game's textures are
-- tinted by it (white keeps their own colors).
local FACING_PATH = [[Interface\Addons\]] .. ADDON_NAME .. [[\Media\Facing]]
facingMarkerShapes = {
    TICK     = { name = "Gold tick", texture = [[Interface\MainMenuBar\UI-ExhaustionTickNormal]], width = 1.5, height = 1.5, out = 0.25 },
    ARROW    = { name = "Arrow", atlas = "NPE_ArrowDown", fallback = FACING_PATH .. "Triangle", width = 0.9, height = 0.9, out = 0.6 },
    TRIANGLE = { name = "Triangle", texture = FACING_PATH .. "Triangle", width = 0.7, height = 0.5, out = 0 },
    CHEVRON  = { name = "Chevron", texture = FACING_PATH .. "Chevron", width = 0.7, height = 0.45, out = 0 },
    DIAMOND  = { name = "Diamond", texture = FACING_PATH .. "Diamond", width = 0.55, height = 0.55, out = 0.5 },
    NOTCH    = { name = "Short line", line = true, height = 0.5, out = 0 },
    LINE     = { name = "Line through the compass", line = true, full = true },
}
facingMarkerShapeOrder = { "TICK", "ARROW", "TRIANGLE", "CHEVRON", "DIAMOND", "NOTCH", "LINE" }

copyPointersDialogName = ADDON_NAME .. "_copyPointers"
StaticPopupDialogs[copyPointersDialogName] = {
    text = "Do you want to proceed?",
    button1 = "Yes",
    button2 = "No",
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

Options = nil
HUD = nil
timer = 0
groupThrottle = 0
player ={x = 0, y = 0, angle = 0}
tomTomActive = nil
poiTypeEnum = {
    DELVE = "Delve",
    RACE = "Race",
    EVENT = "Event",
    HUB = "Hub",
    TAXI = "Taxi",
    PORTAL = "Portal",
    INSTANCE = "Instance",
    LINK = "Link",
    VIGNETTE = "Vignette",
    QUEST = "Quest",
    OTHER = "Other",
}
poiCache = {}
poiCacheContinents = {}
supertrackTargets = {}
groupPointsTable = {}
-- WoW: Forever characters have a surname (UnitName's second value there; on other clients the realm).
IS_FOREVER = WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT
STtexture = { last = {} } -- SuperTracker retexture state; last = what was applied to the icon
editModeActive = false -- the game's Edit Mode is open (EditMode.lua)
directions = {
    [0] = {letter = "N" , main = true },
    [45] = {letter = "NE" , main = false },
    [90] = {letter = "E" , main = true },
    [135] = {letter = "SE" , main = false},
    [180] = {letter = "S" , main = true },
    [225] = {letter = "SW" , main = false },
    [270] = {letter = "W" , main = true },
    [315] = {letter = "NW" , main = false },
    [360] = {letter = "N" , main = true },
}

ADJ_FACTOR = 1 / math.rad(720)
defaultTextureWidth, defaultTextureHeight = 2048, 16
textureWidth, textureHeight = defaultTextureWidth, defaultTextureHeight
-- base size of the markers (Options.IconScale), separate from the ribbon height (textureHeight)
iconSize = defaultTextureHeight
texturePosition = function() return textureWidth * ADJ_FACTOR end
adjCoord, currentFacing = nil, nil

questUnknown = -999
tomTom = -200
corpse = -300
shortestPath = -400 -- Shortest Path Forever's next step (Markers/ShortestPath.lua)
polestar = -500 -- where Polestar's arrow points (Markers/Polestar.lua)
mapPin = -100
selectedPin = -110

defaultTexturePreset = "Classic"
texturePreset = defaultTexturePreset
questPointerIdent = "pointer_"

-- some predefined textures fo poiners (not used in texturePresets)
pointerTextures = {
    ["Arrow Red"] = {
        atlasID = "MiniMap-DeadArrow",
        textureRotate = true,
    },
    ["Arrow Silver"] = {
        atlasID = "MinimapArrow",
        textureScale = 0.8,
        textureRotate = true,
    },
    ["Repeatable Blue"] = {
        atlasID = "UI-QuestPoiRecurring-QuestNumber",
    },
    ["Repeatable Gold"] = {
        atlasID = "UI-QuestPoiRecurring-QuestNumber-SuperTracked",
    },
    ["Arrow Blue small"] = {
        atlasID = "Rotating-MinimapArrow",
        textureScale = 1.35,
        textureRotate = true,
    },
    ["Kite Gold"] = {
        atlasID = "Navigation-Tracked-Arrow",
        textureScale = 0.9,
        textureRotate = true,
    },
    ["Up Green"] = {
        atlasID = "Garr_LevelUpgradeArrow",
        textureScale = 1.35,
        textureRotate = true,
    },
    ["Double Wedge Gold"] = {
        atlasID = "NPE_ArrowUp",
        textureRotate = true,
    },
    ["Wedge Gold"] = {
        atlasID = "NPE_ArrowUpGlow",
        textureRotate = true,
    },
    ["Triangle White"] = {
        atlasID = "Soulbinds_Collection_Scrollbar_Arrow_Up",
        textureScale = 1.35,
        textureRotate = true,
    },
    ["Up Red"] = {
        atlasID = "Vehicle-SilvershardMines-Arrow",
        textureRotate = true,
    },
    ["Triangle Yellow"] = {
        atlasID = "glues-characterSelect-icon-arrowUp",
        textureScale = 1.35,
        textureRotate = true,
    },
    ["Pointer Green"] = {
        atlasID = "loottoast-arrow-green",
        textureScale = 0.8,
        textureRotate = true,
    },
    ["Pointer Blue"] = {
        atlasID = "loottoast-arrow-blue",
        textureScale = 0.8,
        textureRotate = true,
    },
    ["Pointer Purple"] = {
        atlasID = "loottoast-arrow-purple",
        textureScale = 0.8,
        textureRotate = true,
    },
    ["Pointer Orange"] = {
        atlasID = "loottoast-arrow-orange",
        textureScale = 0.8,
        textureRotate = true,
    },
    ["Up Gold"] = {
        atlasID = "poi-door-arrow-up",
        textureScale = 0.8,
        textureRotate = true,
    },
    ["Questionmark Blue"] = {
        atlasID = "QuestRepeatableTurnin",
        textureScale = 0.8,
    },
    ["Event"] = {
        atlasID = "VignetteEvent",
        textureScale = 0.8,
    },
    ["Party"] = {
        atlasID = "PartyMember",
    },
    ["Circle Gold"] = {
        atlasID = "honorsystem-bar-rewardborder-circle",
        textureScale = 0.8,
    },
    ["Circle Silver"] = {
        atlasID = "jailerstower-wayfinder-rewardcircle",
        textureScale = 0.8,
    },
    ["Circle Green"] = {
        atlasID = "talents-node-choiceflyout-circle-greenglow",
        textureScale = 0.8,
    },
    ["Circle White"] = {
        atlasID = "Relic-Rankselected-circle",
        textureScale = 0.8,
    },
    ["Circle Red"] = {
        atlasID = "talents-node-circle-red",
        textureScale = 0.6,
    },
}

-- Shortest Path Forever's pin (the marker of its own compass): a texture file, not an atlas, so it
-- is listed only while the addon is loaded. It points down by itself (pointsDown: flipped by "Point
-- toward the compass" instead of with the rotating textures) and is drawn at its own size
-- (scaleMultiplier; the atlases are drawn 1.5 times larger).
SPF_PIN = "Interface\\AddOns\\ShortestPathForever\\media\\Pin"
if C_AddOns.IsAddOnLoaded("ShortestPathForever") then
    pointerTextures["Shortest Path pin"] = {
        atlasID = SPF_PIN,
        textureScale = 1.2,
        textureRotate = true,
        pointsDown = true,
        scaleMultiplier = 1,
    }
end

-- Polestar's arrows: the files of its own arrow, used from its folder (not copied), so they are
-- listed only while Polestar is loaded. They point up, like the rotating atlases. Most are white
-- shapes that Polestar colors itself: 'polestarTint' takes its arrow colors, far and near
-- (Markers/Polestar.lua: "flat" fades into the near color over Polestar's near range, "dart"
-- switches within 40 m, as its own arrow does). 'overlay' is the second layer drawn over it the
-- same way (the flat arrow's facets, the darts' dark edge), 'overlayColor' its fixed color.
POLESTAR_NAV_MEDIA = "Interface\\AddOns\\Polestar\\Media\\Nav\\"
POLESTAR_UI_MEDIA = "Interface\\AddOns\\Polestar\\Media\\UI\\"
POLESTAR_ARROW = POLESTAR_NAV_MEDIA .. "arrow"
if C_AddOns.IsAddOnLoaded("Polestar") then
    local dartEdge = POLESTAR_UI_MEDIA .. "dart-edge"
    local edgeColor = { r = 0.165, g = 0.102, b = 0 } -- Polestar's Hearth dart edge
    pointerTextures["Polestar arrow"] = {
        atlasID = POLESTAR_ARROW,
        textureRotate = true,
        scaleMultiplier = 1.5,
        polestarTint = "flat",
        overlay = POLESTAR_NAV_MEDIA .. "arrow-facet",
    }
    pointerTextures["Polestar dart"] = {
        atlasID = POLESTAR_UI_MEDIA .. "dart",
        textureRotate = true,
        scaleMultiplier = 1.5,
        polestarTint = "dart",
        overlay = dartEdge,
        overlayColor = edgeColor,
    }
    pointerTextures["Polestar dart, gold"] = {
        atlasID = POLESTAR_UI_MEDIA .. "dart-gold",
        textureRotate = true,
        scaleMultiplier = 1.5,
        overlay = dartEdge,
        overlayColor = edgeColor,
    }
    pointerTextures["Polestar dart, Forever"] = {
        atlasID = POLESTAR_UI_MEDIA .. "dart-forever",
        textureRotate = true,
        scaleMultiplier = 1.5,
    }
end

-- "Quest" Classifications
questPointers = {
	[tomTom] =  "TomTom",
	[corpse] = "Corpse",
	[shortestPath] = "Shortest Path",
	[polestar] = "Polestar",
	[questUnknown] = "Unknown pointer",
    [mapPin] = "User map pin",
    [selectedPin] = "POI map pin",
	[Enum.QuestClassification.Important] = "Important",
	[Enum.QuestClassification.Legendary] = "Legendary",
	[Enum.QuestClassification.Campaign] = "Campaign",
	[Enum.QuestClassification.Calling] = "Calling",
	[Enum.QuestClassification.Meta] = "Meta",
	[Enum.QuestClassification.Normal] = "Quest",
	[Enum.QuestClassification.Questline] = "Questline",
	[Enum.QuestClassification.BonusObjective] = "Bonus",
	[Enum.QuestClassification.Threat] = "Threat",
	[Enum.QuestClassification.WorldQuest] = "WorldQuest",
	[Enum.QuestFrequency.Daily + 100] = "Daily",
	[Enum.QuestFrequency.Weekly + 100] = "Weekly",
    [Enum.QuestFrequency.ResetByScheduler + 100] = "Scheduled",
}

-- Texture Presets
-- At least one of 'atlasIDavailable' or 'reference' must be defined for each preset.
-- 'reference' will inherit the definition from the referenced member within the same preset, but it only supports one level of reference depth.
-- You can use 'reference' in combination with other parameters. When used together, the defined parameters will override the inherited values from the reference. Undefined parameters will be inherited.
-- 'atlasName...' will be displayed in the Texture drop-down box. If not present, some combination of 'questPointers' name and "_available"/"_turn-in" will be used.
-- In 'defaultTexturePreset', all "Quest" classifications from 'questPointers' must be defined.
-- In all other presets, if a member is omitted, the corresponding values from 'defaultTexturePreset' will be used.
-- Currently, only the following parameters can be defined: 'atlasIDavailable', 'atlasIDturnin', 'textureScaleAvailable', 'textureScaleTurnin', 'textureRotateAvailable', and 'textureRotateTurnin'.
-- If 'atlasIDturnin' and other '..Turnin' parameters are not defined, the corresponding 'available' parameter will be used instead.
texturePresets = {
    [defaultTexturePreset] = {
        [tomTom] = {
            atlasIDavailable = "Rotating-MinimapGroupArrow",
            atlasNameAvailable = "Arrow Green small",
            textureScaleAvailable = 1.35,
            textureRotateAvailable = true,
        },
        [corpse] = {
            atlasIDavailable = "DungeonSkull",
            atlasNameAvailable = "Skull",
            textureScaleAvailable = 1.1,
        },
        -- the pin of Shortest Path's own compass (pointerTextures, below)
        [shortestPath] = {
            atlasIDavailable = SPF_PIN,
            atlasNameAvailable = "Shortest Path pin",
            textureScaleAvailable = 1.2,
            textureRotateAvailable = true,
        },
        -- Polestar's own flat arrow (pointerTextures, above)
        [polestar] = {
            atlasIDavailable = POLESTAR_ARROW,
            atlasNameAvailable = "Polestar arrow",
            textureScaleAvailable = 1,
            textureRotateAvailable = true,
        },
        [questUnknown] = {
            atlasIDavailable = "128-Store-Main",
            atlasNameAvailable = "Other",
            textureScaleAvailable = 0.8,
        },
        [mapPin] = {
            atlasIDavailable = "Waypoint-MapPin-Minimap-Tracked",
            atlasNameAvailable = "User pin",
        },
        [selectedPin] = {
            atlasIDavailable = "Waypoint-MapPin-Minimap-Tracked",
            atlasNameAvailable = "User pin",
            textureScaleAvailable = 1.20,
        },
        [Enum.QuestClassification.Important] = {
            reference = Enum.QuestClassification.Normal,
        },
        [Enum.QuestClassification.Legendary] = {
            reference = Enum.QuestClassification.Normal,
        },
        [Enum.QuestClassification.Campaign] = {
            reference = Enum.QuestClassification.Normal,
        },
        [Enum.QuestClassification.Calling] = {
            reference = Enum.QuestClassification.Normal,
        },
        [Enum.QuestClassification.Meta] = {
            reference = Enum.QuestClassification.Normal,
        },
        [Enum.QuestClassification.Normal] = {
            atlasIDavailable = "MiniMap-QuestArrow",
            atlasNameAvailable = "Arrow Gold",
            textureRotateAvailable = true,
        },
        [Enum.QuestClassification.Questline] = {
            reference = Enum.QuestClassification.Normal,
        },
        [Enum.QuestClassification.BonusObjective] = {
            reference = Enum.QuestClassification.WorldQuest
        },
        [Enum.QuestClassification.Threat] = {
            reference = Enum.QuestClassification.WorldQuest
        },
        [Enum.QuestClassification.WorldQuest] = {
            atlasIDavailable = "Rotating-MinimapGuideArrow",
            atlasNameAvailable = "Arrow Gold small",
            textureScaleAvailable = 1.35,
            textureRotateAvailable = true,
        },
        [Enum.QuestFrequency.Daily + 100] = {
            atlasIDavailable = "MiniMap-VignetteArrow",
            atlasNameAvailable = "Arrow Blue",
            textureRotateAvailable = true,
        },
        [Enum.QuestFrequency.Weekly + 100] = {
            reference = Enum.QuestFrequency.Daily + 100,
        },
        [Enum.QuestFrequency.ResetByScheduler + 100] = {
            reference = Enum.QuestFrequency.Daily + 100,
        },
    },
    ["Modern"] = {
        [tomTom] = {
            atlasIDavailable = "Rotating-MinimapGroupArrow",
            atlasIDturnin = "Rotating-MinimapArrow",
            atlasNameAvailable = "Arrow Green small",
            atlasNameTurnin = "Arrow Blue small",
            textureScaleAvailable = 1.35,
            textureRotateAvailable = true,
        },
        [Enum.QuestClassification.Important] = {
            atlasIDavailable = "quest-important-available",
            atlasIDturnin = "quest-important-turnin",
            textureScaleAvailable = 0.8,
            textureScaleTurnin = 0.8,
        },
        [Enum.QuestClassification.Legendary] = {
            atlasIDavailable = "quest-legendary-available",
            atlasIDturnin = "quest-legendary-turnin",
            textureScaleAvailable = 0.8,
            textureScaleTurnin = 0.8,
        },
        [Enum.QuestClassification.Campaign] = {
            atlasIDavailable = "Quest-Campaign-Available",
            atlasIDturnin = "Quest-Campaign-TurnIn",
            textureScaleAvailable = 0.8,
            textureScaleTurnin = 0.8,
        },
        [Enum.QuestClassification.Calling] = {
            atlasIDavailable = "callings-available",
            atlasIDturnin = "callings-turnin",
            textureScaleAvailable = 0.8,
            textureScaleTurnin = 0.8,
        },
        [Enum.QuestClassification.Meta] = {
            atlasIDavailable = "quest-wrapper-available",
            atlasIDturnin = "quest-wrapper-turnin",
            textureScaleAvailable = 0.8,
            textureScaleTurnin = 0.8,
        },
        [Enum.QuestClassification.Normal] = {
            atlasIDavailable = "QuestNormal",
            atlasIDturnin = "QuestTurnin",
            textureScaleAvailable = 0.8,
            textureScaleTurnin = 0.8,
        },
        [Enum.QuestClassification.Questline] = {
            reference = Enum.QuestClassification.Normal,
        },
        [Enum.QuestClassification.BonusObjective] = {
            atlasIDavailable = "QuestBonusObjective",
            atlasIDturnin = "QuestBonusObjective",
            textureScaleAvailable = 1.35,
            textureScaleTurnin = 1.35,
        },
        [Enum.QuestClassification.Threat] = {
            atlasIDavailable = "vignettekillboss",
            atlasIDturnin = "vignettekillboss",
        },
        [Enum.QuestClassification.WorldQuest] = {
            atlasIDavailable = "completiondialog-warwithincampaign-worldquests-icon",
            atlasIDturnin = "completiondialog-warwithincampaign-worldquests-icon",
            textureScaleAvailable = 1.35,
            textureScaleTurnin = 1.35,
        },
        [Enum.QuestFrequency.Daily + 100] = {
            atlasIDavailable = "quest-recurring-available",
            atlasIDturnin = "quest-recurring-turnin",
            textureScaleAvailable = 0.8,
            textureScaleTurnin = 0.8,
        },
        [Enum.QuestFrequency.Weekly + 100] = {
            reference = Enum.QuestFrequency.Daily + 100,
        },
        [Enum.QuestFrequency.ResetByScheduler + 100] = {
            reference = Enum.QuestFrequency.Daily + 100,
        },
    },
    [defaultTexturePreset.." - turn-in"] = {
        [tomTom] = {
            atlasIDavailable = "Rotating-MinimapGroupArrow",
            atlasIDturnin = "Rotating-MinimapArrow",
            atlasNameAvailable = "Arrow Green small",
            atlasNameTurnin = "Arrow Blue small",
            textureScaleAvailable = 1.35,
            textureRotateAvailable = true,
        },
        [Enum.QuestClassification.Important] = {
            reference = Enum.QuestClassification.Normal
        },
        [Enum.QuestClassification.Legendary] = {
            reference = Enum.QuestClassification.Normal
        },
        [Enum.QuestClassification.Campaign] = {
            reference = Enum.QuestClassification.Normal
        },
        [Enum.QuestClassification.Calling] = {
            reference = Enum.QuestClassification.Normal
        },
        [Enum.QuestClassification.Meta] = {
            reference = Enum.QuestFrequency.Daily + 100
        },
        [Enum.QuestClassification.Normal] = {
            atlasIDavailable = "MiniMap-QuestArrow",
            atlasIDturnin = "QuestTurnin",
            textureRotateAvailable = true,
            textureScaleTurnin = 0.8,
            textureRotateTurnin = false,
        },
        [Enum.QuestClassification.Questline] = {
            reference = Enum.QuestClassification.Normal,
        },
        [Enum.QuestClassification.BonusObjective] = {
            reference = Enum.QuestClassification.WorldQuest
        },
        [Enum.QuestClassification.Threat] = {
            reference = Enum.QuestClassification.WorldQuest
        },
        [Enum.QuestClassification.WorldQuest] = {
            atlasIDavailable = "Rotating-MinimapGuideArrow",
            atlasNameAvailable = "Arrow Gold small",
            textureScaleAvailable = 1.35,
            textureRotateAvailable = true,
        },
        [Enum.QuestFrequency.Daily + 100] = {
            atlasIDavailable = "MiniMap-VignetteArrow",
            atlasIDturnin = "QuestRepeatableTurnin",
            textureRotateAvailable = true,
            textureScaleTurnin = 0.8,
            textureRotateTurnin = false,
        },
        [Enum.QuestFrequency.Weekly + 100] = {
            reference = Enum.QuestFrequency.Daily + 100,
        },
        [Enum.QuestFrequency.ResetByScheduler + 100] = {
            reference = Enum.QuestFrequency.Daily + 100,
        },
    },
    [defaultTexturePreset.."/Modern"] = {
        [tomTom] = {
            atlasIDavailable = "Rotating-MinimapGroupArrow",
            atlasIDturnin = "Rotating-MinimapArrow",
            atlasNameAvailable = "Arrow Green small",
            atlasNameTurnin = "Arrow Blue small",
            textureScaleAvailable = 1.35,
            textureRotateAvailable = true,
        },
        [Enum.QuestClassification.Important] = {
            atlasIDavailable = "MiniMap-QuestArrow",
            atlasIDturnin = "quest-important-turnin",
            textureRotateAvailable = true,
            textureScaleAvailable = 1,
            textureRotateTurnin = false,
            textureScaleTurnin = 0.8,
        },
        [Enum.QuestClassification.Legendary] = {
            atlasIDavailable = "MiniMap-QuestArrow",
            atlasIDturnin = "quest-legendary-turnin",
            textureRotateAvailable = true,
            textureScaleAvailable = 1,
            textureRotateTurnin = false,
            textureScaleTurnin = 0.8,
        },
        [Enum.QuestClassification.Campaign] = {
            atlasIDavailable = "MiniMap-QuestArrow",
            atlasIDturnin = "Quest-Campaign-TurnIn",
            textureRotateAvailable = true,
            textureScaleAvailable = 1,
            textureRotateTurnin = false,
            textureScaleTurnin = 0.8,
        },
        [Enum.QuestClassification.Calling] = {
            atlasIDavailable = "MiniMap-QuestArrow",
            atlasIDturnin = "callings-turnin",
            textureRotateAvailable = true,
            textureScaleAvailable = 1,
            textureRotateTurnin = false,
            textureScaleTurnin = 0.8,
        },
        [Enum.QuestClassification.Meta] = {
            atlasIDavailable = "MiniMap-QuestArrow",
            atlasIDturnin = "quest-wrapper-turnin",
            textureRotateAvailable = true,
            textureScaleAvailable = 1,
            textureRotateTurnin = false,
            textureScaleTurnin = 0.8,
        },
        [Enum.QuestClassification.Normal] = {
            atlasIDavailable = "MiniMap-QuestArrow",
            atlasIDturnin = "QuestTurnin",
            atlasNameAvailable = "Arrow Gold",
            textureRotateAvailable = true,
            textureScaleAvailable = 1,
            textureRotateTurnin = false,
            textureScaleTurnin = 0.8,
        },
        [Enum.QuestClassification.Questline] = {
            reference = Enum.QuestClassification.Normal
        },
        [Enum.QuestClassification.BonusObjective] = {
            reference = Enum.QuestClassification.WorldQuest
        },
        [Enum.QuestClassification.Threat] = {
            reference = Enum.QuestClassification.WorldQuest
        },
        [Enum.QuestClassification.WorldQuest] = {
            atlasIDavailable = "Rotating-MinimapGuideArrow",
            atlasNameAvailable = "Arrow Gold small",
            textureScaleAvailable = 1.35,
            textureRotateAvailable = true,
        },
        [Enum.QuestFrequency.Daily + 100] = {
            atlasIDavailable = "MiniMap-VignetteArrow",
            atlasIDturnin = "quest-recurring-turnin",
            textureRotateAvailable = true,
            textureRotateTurnin = false,
            textureScaleTurnin = 0.8,
        },
        [Enum.QuestFrequency.Weekly + 100] = {
            reference = Enum.QuestFrequency.Daily + 100,
        },
        [Enum.QuestFrequency.ResetByScheduler + 100] = {
            reference = Enum.QuestFrequency.Daily + 100,
        },
    },
}
