-- Default settings (AceDB profile defaults) and media registration.
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local pairs, ipairs = pairs, ipairs

local LSM              = LibStub("LibSharedMedia-3.0")

function addToLSM()
    LSM:Register("background", "CompassHUD gradient", [[Interface\Addons\]].. ADDON_NAME .. [[\Media\CompassHUD-gradient]])
    -- a plain border (edge size = its thickness in pixels), for the flat looks (Looks.lua)
    LSM:Register("border", "CompassHUD Pixel", [[Interface\Buttons\WHITE8X8]])
end

Addon.Defaults = {
    -- for the whole account (isPointerTypeUsable, Markers/Common.lua)
    global = {
        SeenPointerTypes    = {},
        ShowAllPointerTypes = false,
    },
    profile = {
        Enabled         = true,
        Debug           = false,
        Minimap         = { hide = true, minimapPos = 220, radius = 80, },
        Compartment     = { hide = false},
        PositionX       = -1,
        PositionY       = -1,
		Degrees         = 180,
	    Interval        = 60,
		Level           = 500,
		Lock            = false,
        PinVisible      = true,
		Scale           = 1,
        HorizontalScale = 1,
        VerticalScale   = 1,
        IconScale       = 1,
        SizeMode        = "SCALE", -- SCALE: HorizontalScale/VerticalScale; PIXELS: Width/Height
        Width           = 0, -- HUD size in pixels (SizeMode PIXELS), set from the current size when switched on
        Height          = 0,
        SizeVersion     = 0, -- 1: IconScale migrated from VerticalScale (see migrateProfile)
		Strata          = 'HIGH',
        Transparency    = 1,
        Border          = 'Blizzard Dialog Gold',
        BorderThickness = 2.5,
        BorderColor     = {r = 255/255, g = 215/255, b = 0/255, a = 1},
        Background      = 'Blizzard Tooltip',
        BackgroundColor = {r = 1, g = 1, b = 1, a = 1},
        -- rounded corners: radius in pixels, 0 = square (Rounded.lua)
        CornerRadius    = 0,
        -- the soft shadow around the compass (Rounded.lua)
        Shadow          = false,
        ShadowSize      = 8,
        ShadowColor     = {r = 0, g = 0, b = 0, a = 0.6},
        -- the facing marker in the middle (PinVisible above; shapes: facingMarkerShapes, Data.lua)
        PinShape        = "TICK",
        PinPosition     = "TOP", -- TOP, BOTTOM, BOTH (not for the line through the compass)
        PinSize         = 1,
        PinThickness    = 2,     -- the line shapes' width in pixels
        PinOffset       = 0,     -- pixels outward (the line through the compass: longer at both ends)
        PinColor        = {r = 1, g = 1, b = 1, a = 1},
        PointerStay     = true,
        StayArrow       = true,
        StayAtlasID     = "NPE_ArrowUp",
        -- "you're there" (Markers/Supertracker.lua hereState)
        HereShow        = true,
        HereYards       = 5,
        HereEffect      = "NONE", -- NONE, RING, CHECK
        HereEffectColor = {r = 0.4, g = 1, b = 0.5, a = 0.8},
        HereText        = "Arrived",  -- in place of the arrival time, within HereYards
        HereAreaText    = "In area",  -- in place of the arrival time, inside the tracked quest's area
        AreaDistanceGlyph = "TARGET", -- areaDistanceGlyphs (Data.lua)
        AreaDistanceGlyphCustom = "",  -- the sign for AreaDistanceGlyph = "CUSTOM"
        Line            = '',
        LineThickness   = 1,
        LinePosition    = 0,
        LineColor       = {r = 255/255, g = 215/255, b = 0/255, a = 1},
        -- fade toward the edges (Compass.lua edgeFadeAt): from EdgeFadeStart (share of the way from
        -- the middle to the edge) the opacity goes from EdgeFadeInner to EdgeFadeOuter along the curve
        EdgeFade        = false,
        EdgeFadeStart   = 0.3,
        EdgeFadeInner   = 1,
        EdgeFadeOuter   = 0.3,
        EdgeFadeCurve   = "SMOOTH", -- LINEAR, EASE_IN, EASE_OUT, SMOOTH
        EdgeFadeFrame   = true,
        EdgeFadeCompass = true,
        EdgeFadeLines   = true,
        EdgeFadeMarkers = true,
        EdgeFadeGroup   = true,
        EdgeFadePointers = true,
        EdgeFadeHeld    = true, -- also markers held at the edge (target outside the field of view)
        Visibility      = "[petbattle] hide; show",
        HideAtNPC       = false,
        HideFar         = false,
        HideTomTomAtTarget = true,
        HidePOIAtTarget = true,
        -- Navigation: TARGET (the target itself), TRANSITION (the game's next exit or portal, for a
        -- target in another zone), ROUTE (the route provider's route, also in the player's zone; else
        -- as TRANSITION: also without a provider). Was UseCurrentMap (migrateProfile).
        OtherZonePointer = "ROUTE",
        TomTomRoute     = true, -- TomTom's crazy arrow: a route to its waypoint (RouteProvider)
        -- who plans the routes (Markers/Route.lua): FARSTRIDER (FarstriderLib) or SPF (Shortest Path
        -- Forever); the other one while the chosen one is not loaded
        RouteProvider   = "FARSTRIDER",
        -- WaypointUI's icon gets the pointer's texture where "Re-texture SuperTracker" is on
        -- (Markers/WaypointUI.lua)
        WaypointUIEnabled = true,
        UseMeters       = false,
        RoundDistance   = false,
        StraightArrivalTime = false,
        HeadingEnabled         = false,
        HeadingDecimals        = 0,
        HeadingTrueNorth       = true,
        HeadingScale           = 1,
        HeadingWidth           = 1,
        HeadingPosition        = 0,
        HeadingTransparency    = 1,
        HeadingBorder          = 'Blizzard Dialog Gold',
        HeadingBorderThickness = 2.5,
        HeadingBorderColor     = {r = 255/255, g = 215/255, b = 0/255, a = 1},
        HeadingBackground      = 'Blizzard Tooltip',
        HeadingBackgroundColor = {r = 1, g = 1, b = 1, a = 1},
        HeadingCornerRadius    = 0,
        HeadingFont          = 'Arial Narrow',
        HeadingFontSize        = 14,
        HeadingFontFlags       = 'OUTLINE',
        HeadingFontColor       = {r = 255/255, g = 215/255, b = 0/255, a = 1},
        HeadingFontPositionV   = 0,
        HeadingFontPositionH   = 0,
        HeadingStrataLevel     = 100,
        PointerFontCustom      = false,
        PointerFont            = "Friz Quadrata TT",
        PointerFontSize        = 12,
        PointerFontFlags       = "",
        PointerFontColor       = {r = 255/255, g = 215/255, b = 0/255, a = 1},
        PointerTitleMaxWidth   = 0,
        PointerLongNames       = "LINES", -- below the compass: ONE line, separate LINES, or lines that WRAP (longNames)
        PointerLongNamesAbove  = "ONE",   -- the same above it (often no room there: the top of the screen)
        SpeechEnabled          = false,
        SpeechSupertracked     = true, -- the marker sources' Speech<prefix>: see registerMarkerSource
        SpeechTomTomArrow      = true,
        SpeechPolestar         = true, -- the Polestar pointer (Markers/Polestar.lua)
        PolestarHidePin        = false, -- experimental: no Map Pin pointer for Polestar's own pin (Markers/Polestar.lua)
        SpeechDistance         = false,
        SpeechOnlyShownNames   = false,
        SpeechDegrees          = 10,
        SpeechDelay            = 0.5,
        SpeechVoice            = -1, -- -1: the voice of the game's text to speech settings
        SpeechRate             = 0,
        SpeechVolume           = 100,
        -- glow in quest areas (Glow.lua); the look (GlowSuper*, GlowOther*) is part of the looks
        GlowEnabled            = true,
        GlowWatched            = true, -- also the other watched quests, not only the supertracked one
        GlowQuestieAreas       = false, -- keep the game's quest areas on while Questie is loaded (its themes switch them off)
        GlowEaseAfter          = 5,    -- seconds inside a quest area until the glow eases down; 0: stays
        GlowEaseTo             = 25,   -- percent of the intensity it eases down to
        GlowSuperColor         = {r = 255/255, g = 215/255, b = 0/255, a = 0.8},
        GlowSuperSize          = 10,
        GlowSuperInset         = 0,    -- pixels the glow starts inside the compass
        GlowSuperIntensity     = 80,   -- percent
        GlowSuperPulse         = false,
        GlowOtherSame          = false, -- the other watched quests use the supertracked look
        GlowOtherColor         = {r = 0, g = 1, b = 1, a = 0.8},
        GlowOtherSize          = 10,
        GlowOtherInset         = 0,
        GlowOtherIntensity     = 80,
        GlowOtherPulse         = false,
        UseCustomCompass             = true,
        CompassTextureTexture           = [[Interface\Addons\]] .. ADDON_NAME .. [[\Media\CompassHUD]],
        CompassCustomMainVisible        = true,
        CompassCustomSecondaryVisible   = true,
        CompassCustomDegreesVisible     = true,
        CompassCustomDegreesSpan        = 15,
        CompassCustomMainFont           = 'Arial Narrow',
        CompassCustomSecondaryFont      = 'Arial Narrow',
        CompassCustomDegreesFont        = 'Arial Narrow',
        CompassCustomMainSize           = 14,
        CompassCustomSecondarySize      = 12,
        CompassCustomDegreesSize        = 9,
        CompassCustomMainPosition       = -3,
        CompassCustomSecondaryPosition  = -3,
        CompassCustomDegreesPosition    = -5,
        CompassCustomMainColor          = {r = 255/255, g = 215/255, b = 0/255, a = 1},
        CompassCustomSecondaryColor     = {r = 0, g = 1, b = 1, a = 1},
        CompassCustomDegreesColor       = {r = 1, g = 1, b = 1, a = 1},
        CompassCustomMainFlags          = 'OUTLINE',
        CompassCustomSecondaryFlags     = 'OUTLINE',
        CompassCustomDegreesFlags       = '',
        CompassCustomTicksPosition      = 'TOP',
        CompassCustomTicksForce         = false,
        GroupShowParty    = true,
        GroupShowRaid     = false,
        GroupPartyFullName = true,
        GroupRaidFullName  = false,
        GroupInterval     = 6,
        GroupShowAllZones = true,
        GroupOffset       = 0,
        GroupStay         = true,
        GroupScale        = 1,
        GroupTexture      = 'PartyMember',
        GroupRotate           = 0,
        GroupZoneDesaturate   = true,
        GroupZoneTransparency = 0.7,
        GroupZoneOffset       = 10,
        GroupZoneScale        = 1,
        GroupZoneTexture      = 'PartyMember',
        GroupZoneRotate       = 0,
        GroupPartyNameShow       = true,
        GroupPartyNameOffset     = 0,
        GroupPartyNameCustomFont = false,
        GroupPartyNameFont       = "Friz Quadrata TT",
        GroupPartyNameFontSize   = 12,
        GroupPartyNameFontFlags  = "",
        GroupPartyNameFontColor  = {r = 255/255, g = 215/255, b = 0/255, a = 1},
        GroupPartyNameClassColor = true,
        GroupRaidNameShow        = true,
        GroupRaidNameOffset      = 10,
        GroupRaidNameCustomFont  = false,
        GroupRaidNameFont        = "Friz Quadrata TT",
        GroupRaidNameFontSize    = 12,
        GroupRaidNameFontFlags   = "",
        GroupRaidNameFontColor   = {r = 255/255, g = 215/255, b = 0/255, a = 1},
        GroupRaidNameClassColor  = true,
        GroupPartyNameBorder          = 'Blizzard Dialog Gold',
        GroupPartyNameBorderThickness = 2.5,
        GroupPartyNameBorderClass     = false,
        GroupPartyNameBorderColor     = {r = 255/255, g = 215/255, b = 0/255, a = 1},
        GroupPartyNameBackground      = 'Blizzard Tooltip',
        GroupPartyNameBackgroundClass = false,
        GroupPartyNameBackgroundColor = {r = 1, g = 1, b = 1, a = 1},
        GroupRaidNameBorder           = 'Blizzard Dialog Gold',
        GroupRaidNameBorderThickness  = 2.5,
        GroupRaidNameBorderClass      = false,
        GroupRaidNameBorderColor      = {r = 255/255, g = 215/255, b = 0/255, a = 1},
        GroupRaidNameBackground       = 'Blizzard Tooltip',
        GroupRaidNameBackgroundClass  = false,
        GroupRaidNameBackgroundColor  = {r = 1, g = 1, b = 1, a = 1},
        GroupPartyNameCornerRadius    = 0,
        GroupRaidNameCornerRadius     = 0,
        -- The marker sources' settings (<prefix>Radius, ...) are added by registerMarkerSource from
        -- markerSourceDefaults below and each source's own defaults (Markers/*.lua). The minimap
        -- icons' filters and other settings of their own:
        POITrackFilter             = {
            [poiTypeEnum.TAXI] = false,
            [poiTypeEnum.TAXI.."_min"] = false,
            [poiTypeEnum.EVENT] = true,
            [poiTypeEnum.INSTANCE] = true,
            [poiTypeEnum.DELVE] = true,
            [poiTypeEnum.HUB] = true,
            [poiTypeEnum.PORTAL] = false,
            [poiTypeEnum.LINK] = false,
            [poiTypeEnum.OTHER] = true,
            [poiTypeEnum.VIGNETTE] = false,
            [poiTypeEnum.RACE] = false,
            [poiTypeEnum.QUEST] = false,
        },
        -- quests from the quest log (Filter tab): which ones, only this zone, icon style
        POITrackQuestWhich         = "both", -- both, active, complete
        POITrackQuestCurrentZone   = false,
        POITrackQuestIcon          = "pointer", -- pointer (like the supertracker), game
        POITrackWholeZone          = {},
        POITrackWQFilter           = "All",
        POITrackWQWholeZone        = false,
        POITrackSTRetexture        = true,
        POITrackWorldmapTexture    = true,
        POITrackWaypointRoundIcons = true,
    },
}

-- The settings every marker source has, named <prefix><name>, with the minimap icons' values. A
-- source changes some of them and adds its own (Enabled, UseMinimapSettings, Supertrack, ...) in
-- its 'defaults' (see registerMarkerSource).
markerSourceDefaults = {
    Enabled          = false,
    Radius           = 1000, -- 0 = whole zone
    Interval         = 30,
    Offset           = 20,
    Scale            = 1,
    RoundIcons       = true, -- square game icons (items, rewards) round with a ring
    OpacityMax       = 0.7,
    OpacityMin       = 0.2,
    OpacitySelected  = 1,
    OpacityMaxRadius = 1000,
    OpacityMinRadius = 100,
    TextsDegrees     = 2.5,
    ShowDistance     = true,
    ShowTTA          = true,
    ShowTitle        = true,
    DistanceOffset   = 0,
    TtaOffset        = 0,
    TitleOffset      = 0,
}

-- Adds a marker source's defaults to the profile defaults: the shared ones, the source's own
-- ('defaults', by name without the prefix) and the fonts of its three texts (distance, time to
-- arrive, name). Each color gets a table of its own (a shared one would link the colors of all
-- texts). Runs while the files load, before AceDB is set up (OnInitialize).
function addMarkerSourceDefaults(prefix, defaults)
    local profile = Addon.Defaults.profile
    for name, value in pairs(markerSourceDefaults) do
        profile[prefix .. name] = value
    end
    for name, value in pairs(defaults or {}) do
        profile[prefix .. name] = value
    end
    for _, text in ipairs({ "Distance", "Tta", "Title" }) do
        profile[prefix .. text .. "CustomFont"] = false
        profile[prefix .. text .. "Font"]       = "Friz Quadrata TT"
        profile[prefix .. text .. "FontSize"]   = 12
        profile[prefix .. text .. "FontColor"]  = {r = 255/255, g = 215/255, b = 0/255, a = 1}
        profile[prefix .. text .. "FontFlags"]  = ""
    end
end
