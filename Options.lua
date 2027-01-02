-- Settings UI: the AceConfig options tables and their construction (per pointer type options and defaults).
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local pairs, ipairs, type = pairs, ipairs, type

local Const = Addon.CONST
local AceDBOptions      = LibStub("AceDBOptions-3.0")
local AceConfig         = LibStub("AceConfig-3.0")
local AceConfigRegistry = LibStub("AceConfigRegistry-3.0")

-- The "Vertical adjustment" of everything that stands above or below the compass: up is positive everywhere
local VERTICAL_SIDE_DESC = "A positive number moves it up, above the compass. A negative number moves it down, below the compass. Its texts go to the same side."

-- Speech page -> What to read out: the compass's own things (the minimap icons add theirs in
-- registerMarkerSource, Markers/Common.lua) and those of the loaded addons (addAddonSpeech)
speechSourceArgs = {
    SpeechSourcesDesc = {
        type = "description",
        order = 1,
        name = "CompassHUD reads the selected marker closest to the direction you're facing. Icons must be visible to be read aloud.",
        width = "full",
    },
    SpeechSupertracked = {
        type = "toggle",
        order = 10,
        name = "Tracked target",
        desc = "Read out the quest, pin or point of interest you're tracking, or your corpse when you're dead.",
        width = 1,
    },
}

-- Something of another addon in that list (A to Z, below our own): the same setting as the "Use text to
-- speech" on the addon's page
--   hidden  function() -> whether the addon isn't loaded (optional)
function addAddonSpeech(key, name, desc, hidden)
    speechSourceArgs[key] = { type = "toggle", order = 100, name = name, desc = desc, hidden = hidden, width = 1 }
end

-- Name rules: the parts a name can have (composeName, Markers/Common.lua), each with a toggle whether it
-- gets a line of its own. All of them are together on the "Long names" tab, grouped by who makes them;
-- those of another addon are on its page too (nameRulesBox).
nameRules = {}        -- [rule of a part] = its setting, for the parts our own code makes
nameRuleSettings = {} -- [setting] = true (Looks.lua: no part of a look)
nameRuleArgs = {
    NameRulesDesc = {
        type = "description",
        order = 1,
        name = "Anything turned off stays on the line before it.",
        width = "full",
    },
}
local LONG_NAMES_PATH = { "Markers", "LongNames", "Lines", "PointerLongNames" }

-- Everything on one line: rules and signs for separate lines do nothing
function onlyOneLineNames()
    return Options.PointerLongNames == "ONE" and Options.PointerLongNamesAbove == "ONE"
end

-- A rule's 'needs' is the key of a toggle the part depends on; 'needsPath' = where that one is
local function nameRuleUnused(rule)
    return rule.needs ~= nil and not Options[rule.needs]
end

-- The toggles of the rules as a titled box; new tables each time, as a box has one place
function nameRulesBox(name, order, rules, hidden)
    local args = {}
    for i, rule in ipairs(rules) do
        args[rule.setting] = {
            type = "toggle",
            order = i,
            name = rule.name,
            desc = rule.desc,
            width = "full",
            arg = rule.needsPath and { needs = rule.needsPath } or nil,
            disabled = rule.needs and function() return nameRuleUnused(rule) end or nil,
            get = function() return Options[rule.setting] end,
            set = function(_, value)
                Options[rule.setting] = value
                Addon:UpdateHUDSettings()
            end,
        }
    end
    return {
        type = "group",
        order = order,
        name = name,
        inline = true,
        arg = { needs = LONG_NAMES_PATH },
        hidden = function()
            if onlyOneLineNames() or hidden and hidden() then return true end
            for _, rule in ipairs(rules) do
                if not nameRuleUnused(rule) then return false end
            end
            return true
        end,
        args = args,
    }
end

-- Registers the rules of a provider: { { setting, name, desc, default, needs, needsPath }, ... }
--   order   10 for our own, 100 for another addon (A to Z)
--   hidden  function() -> whether the addon isn't loaded (optional)
function addNameRules(key, name, order, rules, hidden)
    for _, rule in ipairs(rules) do
        nameRuleSettings[rule.setting] = true
        Addon.Defaults.profile[rule.setting] = rule.default
    end
    nameRuleArgs[key] = nameRulesBox(name, order, rules, hidden)
end

nameRules.Step = "NameRuleStep"
addNameRules("Common", "All pointers", 10, {
    {
        setting = nameRules.Step,
        name = "Next stop or route step",
        desc = "For example, \"Fly to Ironforge\" below \"Thelsamar\". Turned off: \"Thelsamar (Fly to Ironforge)\".",
        default = true,
    },
})

-- 'disabled' for the color, thickness, ... of the border or background (LibSharedMedia) kept in
-- Options[textureKey]: nothing is drawn with "None". orDisabled: what else disables it.
local function noTexture(textureKey, orDisabled)
    return function()
        return Options[textureKey] == "None" or orDisabled ~= nil and orDisabled()
    end
end
-- 'disabled' for the corners of a box ('prefix' of its settings): without border and background there
-- is no box. (Not for the compass itself: its shadow and glow follow the corners too.)
local function noBox(prefix, orDisabled)
    return function()
        return Options[prefix .. "Border"] == "None" and Options[prefix .. "Background"] == "None"
            or orDisabled ~= nil and orDisabled()
    end
end
local function noEdgeLine() return Options.Line == "" end
local function noPartyName() return not Options.GroupPartyNameShow end
local function noRaidName() return not Options.GroupRaidNameShow end

-- The choices of "Long names", below and above the compass (longNames, Markers/Common.lua)
local LONG_NAMES = {
    ONE = "One line",
    LINES = "Separate lines",
    WRAP = "Separate lines, wrap long ones",
}
local LONG_NAMES_SORTING = { "ONE", "LINES", "WRAP" }
local LONG_NAMES_DESC = "|cnNORMAL_FONT_COLOR:One line|r puts the next stop or route step in parentheses after the name.\n\n|cnNORMAL_FONT_COLOR:Separate lines|r puts the quest, objective and next stop on their own lines.\n\nBoth shorten long lines with \"...\" at the maximum width.\n\n|cnNORMAL_FONT_COLOR:Separate lines, wrap long ones|r continues long lines on the next line. Set Maximum name width above 0 to wrap."

Addon.Options = {
    type = "group",
    name = Const.METADATA.NAME,
    args = {
        Tabs = {
            type = "group",
            order = 10,
            name = "Options",
            childGroups = "tab",
            get = function(info)
                return Addon.db.profile[info[#info]]
            end,
            set = function(info, value)
                Addon.db.profile[info[#info]] = value
                Addon:UpdateHUDSettings()
            end,
            args = {
                Settings = {
                    type = "group",
                    order = 10,
                    name = "General",
                    args = {
                        Enabled = {
                            type = "toggle",
                            name = "CompassHUD on",
                            desc = "Turn CompassHUD on or off for this profile. You can always reopen the options through the game's settings.",
                            width = "full",
                            order = 00,
                            set = function(_, value)
                                Addon.db.profile.Enabled = value
                                Addon:ApplyEnabled()
                            end,
                        },
                        Lock = {
                            type = "toggle",
                            name = "Lock compass",
                            width = "full",
                            order = 10,
                        },
                        Minimap = {
                            type = "toggle",
                            name = "Show minimap button",
                            width = 1.5,
                            order = 20,
                            get = function(info) return not Addon.db.profile[info[#info]].hide end,
                            set = function(info, value)
                                Addon.db.profile[info[#info]].hide = not value
                                if Addon.db.profile[info[#info]].hide then
                                    Addon.icon:Hide(Addon.CONST.METADATA.NAME)
                                else
                                    Addon.icon:Show(Addon.CONST.METADATA.NAME)
                                end
                             end,
                        },
                        Compartment = {
                            type = "toggle",
                            name = "Show in AddOns Compartment",
                            width = 1.5,
                            order = 25,
                            get = function(info) return not Addon.db.profile[info[#info]].hide end,
                            set = function(info, value)
                                Addon.db.profile[info[#info]].hide = not value
                                if Addon.db.profile[info[#info]].hide then
                                    if Addon.icon:IsButtonInCompartment(Addon.CONST.METADATA.NAME) then
                                        Addon.icon:RemoveButtonFromCompartment(Addon.CONST.METADATA.NAME)
                                    end
                                else
                                    if not Addon.icon:IsButtonInCompartment(Addon.CONST.METADATA.NAME) then
                                        Addon.icon:AddButtonToCompartment(Addon.CONST.METADATA.NAME)
                                    end
                                end
                             end,
                        },
                        UseMeters = {
                            type = "toggle",
                            name = "Use meters",
                            desc = "Show distances in meters instead of yards. One yard equals 0.9144 meters.",
                            width = 1.5,
                            order = 28,
                        },
                        RoundDistance = {
                            type = "toggle",
                            name = "Show distances as whole numbers",
                            desc = "Round distances below 1,000 to the nearest yard or meter, such as 46 instead of 45.6.",
                            width = 1.5,
                            order = 28.5,
                        },
                        StraightArrivalTime = {
                            type = "toggle",
                            name = "Arrival time for a straight path",
                            desc = "Estimate how long it will take to reach the target at your current speed in a straight line. This can underestimate travel time on winding roads.\n\nTurn it off to account for detours based on your progress over the last 45 seconds.",
                            width = 1.5,
                            order = 28.6,
                        },
                        BlankInterval = { type = "description", order = 29, fontSize = "small",name = "",width = "full", },
                        Interval = {
                            type = "range",
                            order = 30,
                            name = "Update frequency",
                            desc = "Number of updates per second.",
                            min = 1,
                            max = 600,
                            softMin = 5,
                            softMax = 120,
                            step = 1,
                            bigStep = 5,
                        },
                        Degrees = {
                            type = "range",
                            order = 40,
                            name = "Field of view",
                            desc = "Choose how many degrees the compass shows. Higher values show more directions at once.",
                            min = 45,
                            max = 360,
                            softMin = 90,
                            softMax = 270,
                            step = 1,
                            bigStep = 5,
                        },
                        BlankScaleRow = { type = "description", order = 45, fontSize = "small",name = "",width = "full", },
                        Scale = {
                            type = "range",
                            name = "Scale",
                            desc = "Overall scale of the compass and everything on it.",
                            order = 50,
                            min = 0.01,
                            max = 5,
                            softMin = 0.2,
                            softMax = 3,
                            step = 0.01,
                            bigStep = 0.05,
                            isPercent = true,
                        },
                        IconScale = {
                            type = "range",
                            name = "Marker size",
                            desc = "Size of all markers on the compass (pointers, minimap icons, party and raid members, icons of other addons) and their texts. Separate from the compass size; each kind of marker has its own scale on top of this.",
                            order = 55,
                            min = 0.01,
                            max = 5,
                            softMin = 0.2,
                            softMax = 3,
                            step = 0.01,
                            isPercent = true,
                        },
                        ResetSize = {
                            type = "execute",
                            name = "Reset size",
                            desc = "Sets Scale, Width, Height and Marker size back to their defaults (100%, Size by: Scale).",
                            order = 60,
                            confirm = true,
                            confirmText = "Reset the compass and marker size to the defaults?",
                            func = function()
                                Options.SizeMode = "SCALE"
                                Options.Scale = 1
                                Options.HorizontalScale = 1
                                Options.VerticalScale = 1
                                Options.IconScale = 1
                                Addon:UpdateHUDSettings()
                            end,
                        },
                        BlankScale = { type = "description", order = 69, fontSize = "small",name = "",width = "full", },
                        SizeMode = {
                            type = "select",
                            name = "Size by",
                            desc = "Scale: width and height in percent of the default size.\nPixels: exact width and height of the compass, border included (before the overall Scale).\nThe markers keep their own size (Marker size) either way.",
                            order = 70,
                            values = { SCALE = "Scale", PIXELS = "Pixels" },
                            sorting = { "SCALE", "PIXELS" },
                            style = "dropdown",
                            set = function(_, value)
                                if value == "PIXELS" and Options.SizeMode ~= "PIXELS" then
                                    -- start from the current size
                                    local width, height = compassSize()
                                    Options.Width, Options.Height = round(width), round(height)
                                end
                                Options.SizeMode = value
                                Addon:UpdateHUDSettings()
                            end,
                        },
                        Width = {
                            type = "range",
                            name = "Width (pixels)",
                            order = 71,
                            min = 20,
                            max = 4000,
                            softMin = 100,
                            softMax = 2500,
                            step = 1,
                            hidden = function() return Options.SizeMode ~= "PIXELS" end,
                        },
                        Height = {
                            type = "range",
                            name = "Height (pixels)",
                            order = 72,
                            min = 4,
                            max = 300,
                            softMin = 8,
                            softMax = 100,
                            step = 1,
                            hidden = function() return Options.SizeMode ~= "PIXELS" end,
                        },
                        HorizontalScale = {
                            type = "range",
                            name = "Width",
                            order = 71,
                            hidden = function() return Options.SizeMode == "PIXELS" end,
                            min = 0.01,
                            max = 5,
                            softMin = 0.2,
                            softMax = 3,
                            step = 0.01,
                            isPercent = true,
                        },
                        VerticalScale = {
                            type = "range",
                            name = "Height",
                            order = 72,
                            hidden = function() return Options.SizeMode == "PIXELS" end,
                            min = 0.01,
                            max = 5,
                            softMin = 0.2,
                            softMax = 3,
                            step = 0.01,
                            isPercent = true,
                        },
                        BlankStrata = { type = "description", order = 99, fontSize = "small",name = "",width = "full", },
                        Strata = {
                            type = "select",
                            name = "Layer",
                            desc = "What the compass is in front of and behind: windows on a higher layer cover it.",
                            order = 100,
                            values = function()
                                return getStrateLevels()
                            end,
                            sorting = strataLevels,
                            style = "dropdown",
                        },
                        Level  = {
                            type = "range",
                            name = "Order within layer",
                            desc = "Among the windows on the same layer. A higher number brings the compass forward.",
                            order = 101,
                            min = 0,
                            max = 900,
                            softMin = 0,
                            softMax = 900,
                            step = 1,
                            bigStep = 10,
                        },
                        BlankVisibility = { type = "description", order = 499, fontSize = "small",name = "",width = "full", },
                        Visibility = {
                            type = "input",
                            order = 500,
                            name = "When the compass shows",
                            desc = "Use macro conditions to show or hide the compass. For example, '[petbattle][combat] hide;show' hides it during pet battles or combat and shows it otherwise.",
                            width = "full",
                        },
                        HideAtNPC = {
                            type = "toggle",
                            order = 501,
                            name = "Hide while an NPC window is open",
                            desc = "Hide the compass during NPC conversations and while windows such as the auction house, bank, mailbox or merchant are open. Macro conditions can't detect these windows.",
                            width = "full",
                        },
                        Center = {
                            type = "execute",
                            order = 510,
                            name = "Center horizontally",
                            desc = "Moves the compass to the middle of the screen, at the height it has now.",
                            width = 3/2,
                            func = function() Addon:ResetPosition(true, false) end
                        },
                        Reset = {
                            type = "execute",
                            order = 520,
                            name = "Reset position",
                            desc = "Moves the compass to the top middle of the screen.",
                            width = 3/2,
                            func = function() Addon:ResetPosition(true, true) end
                        },
                        Debug = {
                            type = "toggle",
                            name = "Debug",
                            width = "full",
                            order = 900,
                        },
                    },
                },
                Display = {
                    type = "group",
                    order = 20,
                    name = "Appearance",
                    args = {
                        Transparency = {
                            type = "range",
                            order = 20,
                            name = "Opacity",
                            min = 0,
                            max = 1,
                            softMin = 0,
                            softMax = 1,
                            step = 0.01,
                            bigStep = 0.05,
                            isPercent = true,
                        },
                        BlankBorder = { type = "description", order = 29, fontSize = "small",name = "",width = "full", },
                        Border = {
                            type = "select",
                            order = 30,
                            name = "Border",
                            dialogControl = "LSM30_Border",
                            values = AceGUIWidgetLSMlists.border,
                        },
                        BorderColor = {
                            type = "color",
                            order = 40,
                            disabled = noTexture("Border"),
                            name = "Border color",
                            hasAlpha = true,
                            get = function(info)
                                return Options[info[#info]].r, Options[info[#info]].g, Options[info[#info]].b, Options[info[#info]].a
                            end,
                            set = function (info, r, g, b, a)
                                Options[info[#info]].r = r
                                Options[info[#info]].g = g
                                Options[info[#info]].b = b
                                Options[info[#info]].a = a
                                Addon:UpdateHUDSettings()
                            end,
                        },
                        BorderThickness = { -- (stays with the border "None": it is part of compassSize)
                            type = "range",
                            order = 50,
                            name = "Border thickness",
                            desc = "Set the thickness in pixels. It adds to the size of the compass, even without a border.",
                            min = 1,
                            max = 24,
                            step = 0.5,
                        },
                        Background = {
                            type = "select",
                            order = 60,
                            name = "Background",
                            dialogControl = "LSM30_Background",
                            values = AceGUIWidgetLSMlists['background'],
                        },
                        BackgroundColor = {
                            type = "color",
                            order = 70,
                            disabled = noTexture("Background"),
                            name = "Background color",
                            hasAlpha = true,
                            get = function(info)
                                return Options[info[#info]].r, Options[info[#info]].g, Options[info[#info]].b, Options[info[#info]].a
                            end,
                            set = function (info, r, g, b, a)
                                Options[info[#info]].r = r
                                Options[info[#info]].g = g
                                Options[info[#info]].b = b
                                Options[info[#info]].a = a
                                Addon:UpdateHUDSettings()
                            end,
                        },
                        CornerRadius = {
                            type = "range",
                            order = 72,
                            name = "Rounded corners",
                            desc = "Set the corner radius in pixels. Use 0 for square corners. Rounded corners use a solid border in the selected color.",
                            min = 0,
                            max = 16,
                            step = 1,
                        },
                        ShadowGroup = {
                            type = "group",
                            order = 75,
                            name = "Shadow",
                            inline = true,
                            arg = { switch = "Shadow" },
                            args = {
                                Shadow = {
                                    type = "toggle",
                                    order = 10,
                                    name = "Show",
                                    desc = "A soft shadow around the compass.",
                                },
                                ShadowSize = {
                                    type = "range",
                                    order = 20,
                                    name = "Size",
                                    min = 1,
                                    max = 32,
                                    step = 1,
                                    disabled = function() return not Options.Shadow end,
                                },
                                ShadowColor = {
                                    type = "color",
                                    order = 30,
                                    name = "Color",
                                    width = 1/2,
                                    hasAlpha = true,
                                    get = function(info)
                                        return Options[info[#info]].r, Options[info[#info]].g, Options[info[#info]].b, Options[info[#info]].a
                                    end,
                                    set = function (info, r, g, b, a)
                                        Options[info[#info]].r = r
                                        Options[info[#info]].g = g
                                        Options[info[#info]].b = b
                                        Options[info[#info]].a = a
                                        Addon:UpdateHUDSettings()
                                    end,
                                    disabled = function() return not Options.Shadow end,
                                },
                            },
                        },
                        LineGroup = {
                            type = "group",
                            order = 80,
                            name = "Edge line",
                            inline = true,
                            args = {
                                Line = {
                                    type = "select",
                                    order = 10,
                                    name = "Position",
                                    values = {
                                        [""] = "None",
                                        ["TOP"] = "Top",
                                        ["BOTTOM"] = "Bottom",
                                        ["BOTH"] = "Top and bottom",
                                    },
                                    sorting = { "", "TOP", "BOTTOM", "BOTH" },
                                },
                                LineThickness = {
                                    type = "range",
                                    order = 20,
                                    name = "Thickness",
                                    min = 1,
                                    max = 24,
                                    step = 0.5,
                                    disabled = noEdgeLine,
                                },
                                LinePosition = {
                                    type = "range",
                                    order = 30,
                                    disabled = noEdgeLine,
                                    name = "Vertical adjustment",
                                    min = -16,
                                    max = 16,
                                    step = 0.5,
                                },
                                LineColor = {
                                    type = "color",
                                    order = 40,
                                    disabled = noEdgeLine,
                                    name = "Color",
                                    width = 1/2,
                                    hasAlpha = true,
                                    get = function(info)
                                        return Options[info[#info]].r, Options[info[#info]].g, Options[info[#info]].b, Options[info[#info]].a
                                    end,
                                    set = function (info, r, g, b, a)
                                        Options[info[#info]].r = r
                                        Options[info[#info]].g = g
                                        Options[info[#info]].b = b
                                        Options[info[#info]].a = a
                                        Addon:UpdateHUDSettings()
                                    end,
                                },
                            },
                        },
                        FacingGroup = {
                            type = "group",
                            order = 82,
                            name = "Facing marker",
                            inline = true,
                            arg = { switch = "PinVisible" },
                            args = {
                                PinVisible = {
                                    type = "toggle",
                                    order = 10,
                                    name = "Show the facing marker",
                                    desc = "Marks the middle of the compass: the direction you are facing.",
                                    width = "full",
                                },
                                PinShape = {
                                    type = "select",
                                    order = 20,
                                    arg = { findChoices = true },
                                    name = "Shape",
                                    desc = "White preserves the original colors of Gold tick and Arrow. Other colors tint them. The remaining shapes use the exact color you choose.",
                                    values = function()
                                        local values = {}
                                        for key, shape in pairs(facingMarkerShapes) do values[key] = shape.name end
                                        return values
                                    end,
                                    sorting = facingMarkerShapeOrder,
                                    style = "dropdown",
                                    disabled = function() return not Options.PinVisible end,
                                },
                                PinPosition = {
                                    type = "select",
                                    order = 30,
                                    name = "Position",
                                    values = {
                                        TOP = "Top",
                                        BOTTOM = "Bottom",
                                        BOTH = "Top and bottom",
                                    },
                                    sorting = { "TOP", "BOTTOM", "BOTH" },
                                    disabled = function()
                                        local shape = facingMarkerShapes[Options.PinShape]
                                        return not Options.PinVisible or (shape and shape.full)
                                    end,
                                },
                                PinColor = {
                                    type = "color",
                                    order = 40,
                                    name = "Color",
                                    width = 1/2,
                                    hasAlpha = true,
                                    get = function(info)
                                        return Options[info[#info]].r, Options[info[#info]].g, Options[info[#info]].b, Options[info[#info]].a
                                    end,
                                    set = function (info, r, g, b, a)
                                        Options[info[#info]].r = r
                                        Options[info[#info]].g = g
                                        Options[info[#info]].b = b
                                        Options[info[#info]].a = a
                                        Addon:UpdateHUDSettings()
                                    end,
                                    disabled = function() return not Options.PinVisible end,
                                },
                                PinSize = {
                                    type = "range",
                                    order = 50,
                                    name = "Size",
                                    desc = "In relation to the compass height.",
                                    min = 0.1,
                                    max = 5,
                                    softMin = 0.25,
                                    softMax = 3,
                                    step = 0.01,
                                    bigStep = 0.05,
                                    isPercent = true,
                                    disabled = function()
                                        local shape = facingMarkerShapes[Options.PinShape]
                                        return not Options.PinVisible or (shape and shape.full)
                                    end,
                                },
                                PinThickness = {
                                    type = "range",
                                    order = 60,
                                    name = "Line thickness",
                                    desc = "For Short line and Line through the compass.",
                                    min = 1,
                                    max = 16,
                                    step = 0.5,
                                    disabled = function()
                                        local shape = facingMarkerShapes[Options.PinShape]
                                        return not Options.PinVisible or not (shape and shape.line)
                                    end,
                                },
                                PinOffset = {
                                    type = "range",
                                    order = 70,
                                    name = "Vertical adjustment",
                                    desc = "Increase to move the marker outward or decrease to move it inward. For Line through the compass, this adjusts both ends.",
                                    min = -32,
                                    max = 32,
                                    softMin = -16,
                                    softMax = 16,
                                    step = 0.5,
                                    disabled = function() return not Options.PinVisible end,
                                },
                            },
                        },
                        EdgeFadeGroup = {
                            type = "group",
                            order = 85,
                            name = "Fade toward the edges",
                            inline = true,
                            arg = { switch = "EdgeFade" },
                            args = {
                                EdgeFade = {
                                    type = "toggle",
                                    order = 10,
                                    name = "Fade toward the edges",
                                    desc = "Fade the selected parts of the compass toward both edges. Works well with the \"CompassHUD gradient\" background.",
                                    width = "full",
                                },
                                EdgeFadeStart = {
                                    type = "range",
                                    order = 20,
                                    name = "Fading starts at",
                                    desc = "How far from the middle the fading starts: 0% fades from the middle, 90% only near the edge.",
                                    min = 0,
                                    max = 0.95,
                                    step = 0.01,
                                    bigStep = 0.05,
                                    isPercent = true,
                                    disabled = function() return not Options.EdgeFade end,
                                },
                                EdgeFadeCurve = {
                                    type = "select",
                                    order = 30,
                                    name = "Fading",
                                    desc = "How the opacity changes on the way to the edge.",
                                    values = {
                                        LINEAR = "Even",
                                        EASE_IN = "Slow, then faster",
                                        EASE_OUT = "Fast, then slower",
                                        SMOOTH = "Slow at both ends",
                                    },
                                    sorting = { "LINEAR", "EASE_IN", "EASE_OUT", "SMOOTH" },
                                    disabled = function() return not Options.EdgeFade end,
                                },
                                EdgeFadeInner = {
                                    type = "range",
                                    order = 40,
                                    name = "Opacity before fading",
                                    min = 0,
                                    max = 1,
                                    step = 0.01,
                                    bigStep = 0.05,
                                    isPercent = true,
                                    disabled = function() return not Options.EdgeFade end,
                                },
                                EdgeFadeOuter = {
                                    type = "range",
                                    order = 50,
                                    name = "Opacity at the edge",
                                    min = 0,
                                    max = 1,
                                    step = 0.01,
                                    bigStep = 0.05,
                                    isPercent = true,
                                    disabled = function() return not Options.EdgeFade end,
                                },
                                EdgeFadePartsDesc = {
                                    type = "description",
                                    order = 59,
                                    name = "What fades:",
                                    width = "full",
                                },
                                EdgeFadeFrame = {
                                    type = "toggle",
                                    order = 60.5,
                                    name = "Background and border",
                                    disabled = function() return not Options.EdgeFade end,
                                },
                                EdgeFadeCompass = {
                                    type = "toggle",
                                    order = 61,
                                    name = "Compass",
                                    desc = "The compass's letters, degrees and ticks.",
                                    disabled = function() return not Options.EdgeFade end,
                                },
                                EdgeFadeLines = {
                                    type = "toggle",
                                    order = 62,
                                    name = "Edge lines",
                                    arg = { needs = { "Appearance", "Frame", "LineGroup", "Line" } },
                                    disabled = function() return not Options.EdgeFade or noEdgeLine() end,
                                },
                                EdgeFadeMarkers = {
                                    type = "toggle",
                                    order = 63,
                                    name = "Other markers",
                                    desc = "Minimap icons and the icons of other addons.",
                                    disabled = function() return not Options.EdgeFade end,
                                },
                                EdgeFadePointers = {
                                    type = "toggle",
                                    order = 64,
                                    name = "Pointers",
                                    desc = "The pointer to the tracked quest, map pin or waypoint, and every other pointer.",
                                    disabled = function() return not Options.EdgeFade end,
                                },
                                EdgeFadeGroup = {
                                    type = "toggle",
                                    order = 65,
                                    name = "Party and raid",
                                    disabled = function() return not Options.EdgeFade end,
                                },
                                EdgeFadeHeld = {
                                    type = "toggle",
                                    order = 70,
                                    name = "Also markers held at the edge",
                                    desc = "Fade markers held at the edge when they're outside the field of view. Turn this off to skip edge fading for those markers.",
                                    width = "full",
                                    disabled = function() return not Options.EdgeFade end,
                                },
                            },
                        },
                        PointerFontGroup = {
                            type = "group",
                            order = 90,
                            name = "Default marker font",
                            inline = true,
                            args = {
                                PointerFontDesc = {
                                    type = "description",
                                    order = 1,
                                    name = "|cnACCOUNT_WIDE_FONT_COLOR:Markers with a custom font keep it. Party and raid names keep their own colors.|r",
                                    fontSize = "medium",
                                    width = "full",
                                },
                                PointerFontCustom = {
                                    type = "toggle",
                                    order = 10,
                                    name = "Use a default marker font",
                                    desc = "When off, markers without a custom font use the game's default font (GameFontNormal).",
                                    width = "full",
                                },
                                PointerFont = {
                                    type = "select",
                                    order = 20,
                                    name = "Font",
                                    width = 1,
                                    dialogControl = "LSM30_Font",
                                    values = AceGUIWidgetLSMlists['font'],
                                    disabled = function() return not Options.PointerFontCustom end,
                                },
                                PointerFontSize = {
                                    type = "range",
                                    order = 30,
                                    name = "Size",
                                    width = 3/4,
                                    min = 2,
                                    max = 36,
                                    step = 0.5,
                                    disabled = function() return not Options.PointerFontCustom end,
                                },
                                PointerFontFlags = {
                                    type = "select",
                                    order = 40,
                                    name = "Outline",
                                    width = 3/4,
                                    values = {
                                        [""] = "None",
                                        ["OUTLINE"] = "Normal",
                                        ["THICKOUTLINE"] = "Thick",
                                    },
                                    disabled = function() return not Options.PointerFontCustom end,
                                },
                                PointerFontColor = {
                                    type = "color",
                                    order = 50,
                                    name = "Color",
                                    width = 1/2,
                                    hasAlpha = true,
                                    get = function(info)
                                        return Options[info[#info]].r, Options[info[#info]].g, Options[info[#info]].b, Options[info[#info]].a
                                    end,
                                    set = function (info, r, g, b, a)
                                        Options[info[#info]].r = r
                                        Options[info[#info]].g = g
                                        Options[info[#info]].b = b
                                        Options[info[#info]].a = a
                                        Addon:UpdateHUDSettings()
                                    end,
                                    disabled = function() return not Options.PointerFontCustom end,
                                },
                                -- the names' row below the font's, however wide the window is
                                PointerNamesBreak = { type = "description", order = 55, name = "", width = "full" },
                                PointerTitleMaxWidth = {
                                    type = "range",
                                    order = 70,
                                    name = "Maximum name width",
                                    desc = "Set the maximum width of each name line above and below the compass. Long names below and Long names above decide what happens to longer ones. Set to 0 for no limit.",
                                    width = 1.5,
                                    min = 0,
                                    max = 1000,
                                    softMax = 600,
                                    step = 5,
                                },
                                PointerLongNames = {
                                    type = "select",
                                    order = 60,
                                    name = "Long names below",
                                    arg = { offChoice = "ONE" }, -- (for the search: what it hides)
                                    desc = "For pointers and markers whose texts are below the compass.\n\n" .. LONG_NAMES_DESC,
                                    width = 1.5,
                                    values = LONG_NAMES,
                                    sorting = LONG_NAMES_SORTING,
                                },
                                PointerLongNamesAbove = {
                                    type = "select",
                                    order = 65,
                                    name = "Long names above",
                                    desc = "For pointers and markers whose texts are above the compass. One line fits best when the compass is at the top of the screen.\n\n" .. LONG_NAMES_DESC,
                                    width = 1.5,
                                    values = LONG_NAMES,
                                    sorting = LONG_NAMES_SORTING,
                                },
                                PointerNameSigns = {
                                    type = "input",
                                    order = 67,
                                    name = "Also split names at",
                                    desc = "Your own signs at which a name starts a new line, with spaces between them. For example, \"- :\" splits \"Wanted: Ghostmaw\" and \"Cave - Entrance\", and \"(\" puts \"(Innkeeper)\" on its own line.\n\nA sign counts only next to a space, so \"12:30\" stays together. Names shown on one line don't change.",
                                    width = 1.5,
                                    arg = { needs = LONG_NAMES_PATH },
                                    disabled = onlyOneLineNames,
                                },
                            },
                        },
                    },
                },
                CompassHUD = {
                    type = "group",
                    order = 30,
                    name = "Directions",
                    args = {
                        CustomCompass = {
                            type = "group",
                            order = 20,
                            name = "Letters, degrees and ticks",
                            inline = true,
                            args = {
                                MainCardinal = {
                                    type = "group",
                                    order = 10,
                                    name = "Cardinal directions (N, E, S, W)",
                                    inline = true,
                                    arg = { switch = "CompassCustomMainVisible" },
                                    args = {
                                        CompassCustomMainVisible = {
                                            type = "toggle",
                                            order = 10,
                                            name = "Enabled",
                                        },
                                        CompassCustomMainPosition = {
                                            type = "range",
                                            order = 15,
                                            name = "Vertical adjustment",
                                            min = -64,
                                            max = 64,
                                            step = 1,
                                        },
                                        Blank1 = { type = "description", order = 19, fontSize = "small",name = "",width = "full", },
                                        CompassCustomMainFont = {
                                            type = "select",
                                            order = 20,
                                            name = "Font",
                                            width = 1,
                                            dialogControl = "LSM30_Font",
                                            values = AceGUIWidgetLSMlists['font'],
                                        },
                                        CompassCustomMainSize = {
                                            type = "range",
                                            order = 30,
                                            name = "Size",
                                            width = 3/4,
                                            min = 2,
                                            max = 36,
                                            step = 0.5,
                                        },
                                        CompassCustomMainFlags = {
                                            type = "select",
                                            order = 40,
                                            name = "Outline",
                                            width = 3/4,
                                            values = {
                                                [""] = "None",
                                                ["OUTLINE"] = "Normal",
                                                ["THICKOUTLINE"] = "Thick",
                                            },
                                        },
                                        CompassCustomMainColor = {
                                            type = "color",
                                            order = 50,
                                            name = "Color",
                                            width = 1/2,
                                            hasAlpha = true,
                                            get = function(info)
                                                return Options[info[#info]].r, Options[info[#info]].g, Options[info[#info]].b, Options[info[#info]].a
                                            end,
                                            set = function (info, r, g, b, a)
                                                Options[info[#info]].r = r
                                                Options[info[#info]].g = g
                                                Options[info[#info]].b = b
                                                Options[info[#info]].a = a
                                                Addon:UpdateHUDSettings()
                                            end,
                                        },
                                    },
                                },
                                SecondaryCardinal = {
                                    type = "group",
                                    order = 20,
                                    name = "Ordinal directions (NE, SE, SW, NW)",
                                    inline = true,
                                    arg = { switch = "CompassCustomSecondaryVisible" },
                                    args = {
                                        CompassCustomSecondaryVisible = {
                                            type = "toggle",
                                            order = 10,
                                            name = "Enabled",
                                        },
                                        CompassCustomSecondaryPosition = {
                                            type = "range",
                                            order = 15,
                                            name = "Vertical adjustment",
                                            min = -64,
                                            max = 64,
                                            step = 1,
                                        },
                                        Blank1 = { type = "description", order = 19, fontSize = "small",name = "",width = "full", },
                                        CompassCustomSecondaryFont = {
                                            type = "select",
                                            order = 20,
                                            name = "Font",
                                            width = 1,
                                            dialogControl = "LSM30_Font",
                                            values = AceGUIWidgetLSMlists['font'],
                                        },
                                        CompassCustomSecondarySize = {
                                            type = "range",
                                            order = 30,
                                            name = "Size",
                                            width = 3/4,
                                            min = 2,
                                            max = 36,
                                            step = 0.5,
                                        },
                                        CompassCustomSecondaryFlags = {
                                            type = "select",
                                            order = 40,
                                            name = "Outline",
                                            width = 3/4,
                                            values = {
                                                [""] = "None",
                                                ["OUTLINE"] = "Normal",
                                                ["THICKOUTLINE"] = "Thick",
                                            },
                                        },
                                        CompassCustomSecondaryColor = {
                                            type = "color",
                                            order = 50,
                                            name = "Color",
                                            width = 1/2,
                                            hasAlpha = true,
                                            get = function(info)
                                                return Options[info[#info]].r, Options[info[#info]].g, Options[info[#info]].b, Options[info[#info]].a
                                            end,
                                            set = function (info, r, g, b, a)
                                                Options[info[#info]].r = r
                                                Options[info[#info]].g = g
                                                Options[info[#info]].b = b
                                                Options[info[#info]].a = a
                                                Addon:UpdateHUDSettings()
                                            end,
                                        },
                                    },
                                },
                                Degrees = {
                                    type = "group",
                                    order = 30,
                                    name = "Degrees",
                                    inline = true,
                                    arg = { switch = "CompassCustomDegreesVisible" },
                                    args = {
                                        CompassCustomDegreesVisible = {
                                            type = "toggle",
                                            order = 10,
                                            name = "Enabled",
                                        },
                                        CompassCustomDegreesPosition = {
                                            type = "range",
                                            order = 15,
                                            name = "Vertical adjustment",
                                            min = -64,
                                            max = 64,
                                            step = 1,
                                        },
                                        CompassCustomDegreesSpan = {
                                            type = "range",
                                            order = 18,
                                            name = "Degree interval",
                                            min = 5,
                                            max = 90,
                                            softMin = 5,
                                            softMax = 45,
                                            step = 1,
                                            bigStep = 5,
                                        },
                                        Blank1 = { type = "description", order = 19, fontSize = "small",name = "",width = "full", },
                                        CompassCustomDegreesFont = {
                                            type = "select",
                                            order = 20,
                                            name = "Font",
                                            width = 1,
                                            dialogControl = "LSM30_Font",
                                            values = AceGUIWidgetLSMlists['font'],
                                        },
                                        CompassCustomDegreesSize = {
                                            type = "range",
                                            order = 30,
                                            name = "Size",
                                            width = 3/4,
                                            min = 2,
                                            max = 36,
                                            step = 0.5,
                                        },
                                        CompassCustomDegreesFlags = {
                                            type = "select",
                                            order = 40,
                                            name = "Outline",
                                            width = 3/4,
                                            values = {
                                                [""] = "None",
                                                ["OUTLINE"] = "Normal",
                                                ["THICKOUTLINE"] = "Thick",
                                            },
                                        },
                                        CompassCustomDegreesColor = {
                                            type = "color",
                                            order = 50,
                                            name = "Color",
                                            width = 1/2,
                                            hasAlpha = true,
                                            get = function(info)
                                                return Options[info[#info]].r, Options[info[#info]].g, Options[info[#info]].b, Options[info[#info]].a
                                            end,
                                            set = function (info, r, g, b, a)
                                                Options[info[#info]].r = r
                                                Options[info[#info]].g = g
                                                Options[info[#info]].b = b
                                                Options[info[#info]].a = a
                                                Addon:UpdateHUDSettings()
                                            end,
                                        },
                                    },
                                },
                                CompassCustomTicksPosition = {
                                    type = "select",
                                    order = 90,
                                    name = "Tick position",
                                    values = {
                                        [""] = "No ticks",
                                        ["TOP"] = "Top",
                                        ["BOTTOM"] = "Bottom",
                                        ["BOTH"] = "Top and bottom",
                                    },
                                },
                                CompassCustomTicksForce = {
                                    type = "toggle",
                                    order = 100,
                                    name = "Force ticks",
                                    desc = "Display ticks even if letters or degrees are not visible.",
                                    disabled = function() return Options.CompassCustomTicksPosition == "" end,
                                },
                            },
                        },
                    },
                },
                Heading ={
                    type = "group",
                    arg = { switch = "HeadingEnabled" },
                    order = 40,
                    name = "Heading",
                    args = {
                        HeadingEnabled = {
                            type = "toggle",
                            name = "Show heading",
                            width = "full",
                            order = 0,
                        },
                        HeadingTrueNorth = {
                            type = "toggle",
                            name = "Show north as 360°",
                            order = 5,
                        },
                        HeadingDecimals = {
                            type = "range",
                            order = 10,
                            name = "Decimal places",
                            desc = "Use -1 to round to the nearest 5° or -2 to round to the nearest 10°.",
                            min = -2,
                            max = 3,
                            step = 1,
                        },
                        Blank0 = { type = "description", order = 19, fontSize = "small",name = "",width = "full", },
                        HeadingScale = {
                            type = "range",
                            order = 20,
                            name = "Scale",
                            min = 0.01,
                            max = 5,
                            softMin = 0.2,
                            softMax = 3,
                            step = 0.01,
                            bigStep = 0.05,
                            isPercent = true,
                        },
                        HeadingWidth = {
                            type = "range",
                            order = 20,
                            name = "Width",
                            min = 0.01,
                            max = 5,
                            softMin = 0.2,
                            softMax = 3,
                            step = 0.01,
                            bigStep = 0.05,
                            isPercent = true,
                        },
                        HeadingPosition = {
                            type = "range",
                            order = 20,
                            name = "Vertical adjustment",
                            min = -64,
                            max = 64,
                            step = 1,
                        },
                        Blank1 = { type = "description", order = 29, fontSize = "small",name = "",width = "full", },
                        HeadingTransparency = {
                            type = "range",
                            order = 30,
                            name = "Opacity",
                            min = 0,
                            max = 1,
                            softMin = 0,
                            softMax = 1,
                            step = 0.01,
                            bigStep = 0.05,
                            isPercent = true,
                        },
                        HeadingStrataLevel = {
                            type = "range",
                            order = 35,
                            name = "Order within layer",
                            desc = "Positive values bring the heading in front of the compass. Negative values move it behind the compass.",
                            min = -100,
                            max = 100,
                            step = 1,
                        },
                        Blank2 = { type = "description", order = 39, fontSize = "small",name = "",width = "full", },
                        HeadingBorder = {
                            type = "select",
                            order = 40,
                            name = "Border",
                            dialogControl = "LSM30_Border",
                            values = AceGUIWidgetLSMlists.border,
                        },
                        HeadingBorderColor = {
                            type = "color",
                            disabled = noTexture("HeadingBorder"),
                            order = 50,
                            name = "Border color",
                            hasAlpha = true,
                            get = function(info)
                                return Options[info[#info]].r, Options[info[#info]].g, Options[info[#info]].b, Options[info[#info]].a
                            end,
                            set = function (info, r, g, b, a)
                                Options[info[#info]].r = r
                                Options[info[#info]].g = g
                                Options[info[#info]].b = b
                                Options[info[#info]].a = a
                                Addon:UpdateHUDSettings()
                            end,
                        },
                        HeadingBorderThickness = {
                            type = "range",
                            disabled = noTexture("HeadingBorder"),
                            order = 60,
                            name = "Border thickness",
                            min = 1,
                            max = 24,
                            step = 0.5,
                        },
                        HeadingBackground = {
                            type = "select",
                            order = 70,
                            name = "Background",
                            dialogControl = "LSM30_Background",
                            values = AceGUIWidgetLSMlists['background'],
                        },
                        HeadingBackgroundColor = {
                            type = "color",
                            disabled = noTexture("HeadingBackground"),
                            order = 80,
                            name = "Background color",
                            hasAlpha = true,
                            get = function(info)
                                return Options[info[#info]].r, Options[info[#info]].g, Options[info[#info]].b, Options[info[#info]].a
                            end,
                            set = function (info, r, g, b, a)
                                Options[info[#info]].r = r
                                Options[info[#info]].g = g
                                Options[info[#info]].b = b
                                Options[info[#info]].a = a
                                Addon:UpdateHUDSettings()
                            end,
                        },
                        HeadingCornerRadius = {
                            type = "range",
                            disabled = noBox("Heading"),
                            order = 85,
                            name = "Rounded corners",
                            desc = "Set the corner radius in pixels. Use 0 for square corners. Rounded corners use a solid border in the selected color.",
                            min = 0,
                            max = 16,
                            step = 1,
                        },
                        HeadingText = { type = "header", order = 89, name = "Text settings", },
                        HeadingFont = {
                            type = "select",
                            order = 90,
                            name = "Font",
                            width = 1,
                            dialogControl = "LSM30_Font",
                            values = AceGUIWidgetLSMlists['font'],
                        },
                        HeadingFontSize = {
                            type = "range",
                            order = 100,
                            name = "Size",
                            width = 3/4,
                            min = 2,
                            max = 36,
                            step = 0.5,
                        },
                        HeadingFontFlags = {
                            type = "select",
                            order = 110,
                            name = "Outline",
                            width = 3/4,
                            values = {
                                [""] = "None",
                                ["OUTLINE"] = "Normal",
                                ["THICKOUTLINE"] = "Thick",
                            },
                        },
                        HeadingFontColor = {
                            type = "color",
                            order = 120,
                            name = "Color",
                            width = 1/2,
                            hasAlpha = true,
                            get = function(info)
                                return Options[info[#info]].r, Options[info[#info]].g, Options[info[#info]].b, Options[info[#info]].a
                            end,
                            set = function (info, r, g, b, a)
                                Options[info[#info]].r = r
                                Options[info[#info]].g = g
                                Options[info[#info]].b = b
                                Options[info[#info]].a = a
                                Addon:UpdateHUDSettings()
                            end,
                        },
                        HeadingFontPositionV = {
                            type = "range",
                            order = 130,
                            name = "Vertical adjustment",
                            width = 3/2,
                            min = -64,
                            max = 64,
                            step = 1,
                        },
                        HeadingFontPositionH = {
                            type = "range",
                            order = 140,
                            name = "Horizontal adjustment",
                            width = 3/2,
                            min = -64,
                            max = 64,
                            step = 1,
                        },
                    },
                },
                Speech = {
                    type = "group",
                    arg = { switch = "SpeechEnabled" },
                    order = 50,
                    name = "Speech",
                    args = {
                        SpeechDesc = {
                            type = "description",
                            order = 1,
                            name = "|cnACCOUNT_WIDE_FONT_COLOR:The game's text to speech reads a marker's name when you face it. Keep facing it and you'll hear it only once.|r\n",
                            fontSize = "medium",
                            width = "full",
                        },
                        -- (the settings below are hidden then: hideUnusableOptions)
                        SpeechUnavailable = {
                            type = "description",
                            order = 9,
                            name = WARNING_COLOR .. "Text to speech isn't available in this game version.|r",
                            fontSize = "medium",
                            width = "full",
                            hidden = function() return speechAvailable() end,
                        },
                        SpeechEnabled = {
                            type = "toggle",
                            order = 10,
                            name = "Read out what you are facing",
                            width = "full",
                            disabled = function() return not speechAvailable() end,
                        },
                        SpeechSources = {
                            type = "group",
                            order = 20,
                            name = "What to read out",
                            inline = true,
                            hidden = function() return not Options.SpeechEnabled end,
                            args = speechSourceArgs,
                        },
                        SpeechDistance = {
                            type = "toggle",
                            order = 30,
                            name = "Also read out the distance",
                            desc = "E.g. \"Innkeeper Farley, 45 yards\". Yards or meters as set in Marker settings.",
                            width = "full",
                            disabled = function() return not Options.SpeechEnabled end,
                        },
                        SpeechOnlyShownNames = {
                            type = "toggle",
                            order = 31,
                            name = "Only read out names shown on the compass",
                            desc = "Skip markers whose names are hidden. To change when names appear, adjust Text visibility angle under Marker settings -> Shared icons -> Texts or on the marker's own page.",
                            width = "full",
                            disabled = function() return not Options.SpeechEnabled end,
                        },
                        SpeechDegrees = {
                            type = "range",
                            order = 50,
                            name = "Facing angle",
                            desc = "Set how many degrees to either side count as facing a marker.",
                            min = 1,
                            max = 45,
                            step = 1,
                            disabled = function() return not Options.SpeechEnabled end,
                        },
                        SpeechDelay = {
                            type = "range",
                            order = 60,
                            name = "Delay (seconds)",
                            desc = "How long you need to face a marker before its name is read aloud. A longer delay skips markers you turn past quickly.",
                            min = 0,
                            max = 3,
                            step = 0.1,
                            disabled = function() return not Options.SpeechEnabled end,
                        },
                        BlankVoice = { type = "description", order = 69, fontSize = "small",name = "",width = "full", },
                        SpeechVoice = {
                            type = "select",
                            order = 70,
                            name = "Voice",
                            arg = { wide = true, findChoices = true }, -- (the voices' names are long)
                            values = function() return getSpeechVoices() end,
                            disabled = function() return not Options.SpeechEnabled end,
                        },
                        SpeechTest = {
                            type = "execute",
                            order = 75,
                            name = "Test",
                            -- (everyday words only: the voices spell out "HUD")
                            func = function() speakText("Your compass can talk now. Turn left at the next dragon.") end,
                            disabled = function() return not speechAvailable() end,
                        },
                        BlankRate = { type = "description", order = 79, fontSize = "small",name = "",width = "full", },
                        SpeechRate = {
                            type = "range",
                            order = 80,
                            name = "Rate",
                            min = -10,
                            max = 10,
                            step = 1,
                            disabled = function() return not Options.SpeechEnabled end,
                        },
                        SpeechVolume = {
                            type = "range",
                            order = 90,
                            name = "Volume",
                            min = 0,
                            max = 100,
                            step = 1,
                            disabled = function() return not Options.SpeechEnabled end,
                        },
                        SpeechChannelNote = {
                            type = "description",
                            order = 100,
                            name = "\nText to speech has its own volume, separate from the game's sound channels.",
                            width = "full",
                        },
                    },
                },
                Glow = {
                    type = "group",
                    arg = { switch = "GlowEnabled" },
                    order = 55,
                    name = "Glow",
                    args = {
                        GlowDesc = {
                            type = "description",
                            order = 1,
                            name = "|cnACCOUNT_WIDE_FONT_COLOR:Makes the compass glow while you are inside the area of a quest (the highlighted area on the map).|r\n",
                            fontSize = "medium",
                            width = "full",
                        },
                        GlowUnavailable = {
                            type = "description",
                            order = 9,
                            name = WARNING_COLOR .. "The glow isn't available in this game version: it can't tell when you are inside a quest's area.|r",
                            fontSize = "medium",
                            width = "full",
                            hidden = function() return glowAvailable() end,
                        },
                        GlowEnabled = {
                            type = "toggle",
                            order = 10,
                            name = "Glow inside quest areas",
                            width = "full",
                            disabled = function() return not glowAvailable() end,
                        },
                        GlowEaseAfter = {
                            type = "range",
                            order = 25,
                            name = "Dim after (seconds)",
                            desc = "The glow starts at full strength each time you enter a quest area. Set how long it stays bright before dimming. Set to 0 to keep it at full strength.",
                            width = 1.6,
                            min = 0,
                            max = 60,
                            step = 1,
                            disabled = function() return not Options.GlowEnabled end,
                        },
                        GlowEaseTo = {
                            type = "range",
                            order = 26,
                            name = "Dim to (%)",
                            desc = "Choose how much of the original intensity remains after the glow dims.",
                            width = 1.6,
                            min = 0,
                            max = 100,
                            step = 5,
                            arg = { needs = "GlowEaseAfter" }, -- (for the search)
                            disabled = function() return not Options.GlowEnabled or Options.GlowEaseAfter == 0 end,
                        },
                        GlowSuper = {
                            type = "group",
                            order = 30,
                            name = "Tracked quest",
                            inline = true,
                            arg = { needs = { "QuestAreas", "GlowBox", "GlowEnabled" } }, -- (for the search)
                            hidden = function() return not Options.GlowEnabled or not glowAvailable() end,
                            args = {
                                GlowSuperColor = {
                                    type = "color",
                                    order = 10,
                                    name = "Color",
                                    hasAlpha = true,
                                    get = function(info)
                                        local c = Options[info[#info]]
                                        return c.r, c.g, c.b, c.a
                                    end,
                                    set = function(info, r, g, b, a)
                                        local c = Options[info[#info]]
                                        c.r, c.g, c.b, c.a = r, g, b, a
                                        Addon:UpdateHUDSettings()
                                    end,
                                },
                                GlowSuperSize = {
                                    type = "range",
                                    order = 20,
                                    name = "Size",
                                    desc = "How far the glow reaches out from the compass, in pixels.",
                                    min = 2,
                                    max = 64,
                                    step = 1,
                                },
                                GlowSuperInset = {
                                    type = "range",
                                    order = 22,
                                    name = "Inset",
                                    desc = "How far the glow extends inside the border, in pixels. Set to 0 for an outward glow only. The inner glow shows through a transparent background.",
                                    min = 0,
                                    max = 30,
                                    step = 1,
                                },
                                GlowSuperIntensity = {
                                    type = "range",
                                    order = 25,
                                    name = "Intensity (%)",
                                    min = 5,
                                    max = 100,
                                    step = 5,
                                },
                                GlowSuperPulse = {
                                    type = "toggle",
                                    order = 30,
                                    name = "Pulse",
                                },
                            },
                        },
                        GlowOther = {
                            type = "group",
                            order = 40,
                            name = "Other watched quests",
                            inline = true,
                            arg = { switch = "GlowWatched", needs = { "QuestAreas", "GlowBox", "GlowEnabled" } },
                            hidden = function() return not Options.GlowEnabled or not glowAvailable() end,
                            args = {
                                GlowWatched = {
                                    type = "toggle",
                                    order = 1,
                                    name = "Also glow in the area of other watched quests",
                                    desc = "The game can only detect areas for quests you're watching.",
                                    width = "full",
                                },
                                GlowOtherSame = {
                                    type = "toggle",
                                    order = 5,
                                    name = "Same as for the tracked quest",
                                    width = "full",
                                    disabled = function() return not Options.GlowWatched end,
                                },
                                GlowOtherColor = {
                                    type = "color",
                                    order = 10,
                                    name = "Color",
                                    hasAlpha = true,
                                    disabled = function() return Options.GlowOtherSame or not Options.GlowWatched end,
                                    get = function(info)
                                        local c = Options[info[#info]]
                                        return c.r, c.g, c.b, c.a
                                    end,
                                    set = function(info, r, g, b, a)
                                        local c = Options[info[#info]]
                                        c.r, c.g, c.b, c.a = r, g, b, a
                                        Addon:UpdateHUDSettings()
                                    end,
                                },
                                GlowOtherSize = {
                                    type = "range",
                                    order = 20,
                                    name = "Size",
                                    desc = "How far the glow reaches out from the compass, in pixels.",
                                    min = 2,
                                    max = 64,
                                    step = 1,
                                    disabled = function() return Options.GlowOtherSame or not Options.GlowWatched end,
                                },
                                GlowOtherInset = {
                                    type = "range",
                                    order = 22,
                                    name = "Inset",
                                    desc = "How far the glow extends inside the border, in pixels. Set to 0 for an outward glow only. The inner glow shows through a transparent background.",
                                    min = 0,
                                    max = 30,
                                    step = 1,
                                    disabled = function() return Options.GlowOtherSame or not Options.GlowWatched end,
                                },
                                GlowOtherIntensity = {
                                    type = "range",
                                    order = 25,
                                    name = "Intensity (%)",
                                    min = 5,
                                    max = 100,
                                    step = 5,
                                    disabled = function() return Options.GlowOtherSame or not Options.GlowWatched end,
                                },
                                GlowOtherPulse = {
                                    type = "toggle",
                                    order = 30,
                                    name = "Pulse",
                                    disabled = function() return Options.GlowOtherSame or not Options.GlowWatched end,
                                },
                            },
                        },
                    },
                },
            },
        },
    },
}

SupertrackerOptions = {
    type = "group",
    order = 10,
    name = "Tracked target",
    childGroups = "tab",
    args = {
        General = {
            type = "group",
            order = 10,
            name = "General",
            get = function(info)
                return Addon.db.profile[info[#info]]
            end,
            set = function(info, value)
                Addon.db.profile[info[#info]] = value
                Addon:UpdateHUDSettings()
            end,
            args = {
                PointerStay = {
                    type = "toggle",
                    name = "Pointers stay at the compass's edge",
                    desc = "A pointer whose target is outside the compass stays at the edge on the side where the target lies.",
                    width = 1.5,
                    order = 50,
                },
                StayArrow = {
                    type = "toggle",
                    name = "Arrow at the edge",
                    desc = "Show a small arrow toward an off-screen target when its marker stays at the compass edge. Icons with Edge rotation turn instead.",
                    width = 1.5,
                    order = 60,
                    -- (also for markers that stay at the edge, e.g. Polestar's leg end)
                    disabled = function() return not (Options.PointerStay or markersCanStay()) end,
                },
                HeaderNavigation = { type = "header", order = 62, name = "Navigation" },
                OtherZonePointer = {
                    type = "select",
                    arg = { findChoices = true },
                    name = "Navigation",
                    desc = function()
                        return "Where the pointer leads:\n"
                            .. "|cffffd100The target itself|r: straight there.\n"
                            .. "|cffffd100The game's next exit or portal|r: for a target in another zone."
                            .. (routeProviders() and "\n|cffffd100A route|r: step by step (flight master, dock, portal), see Route provider." or "")
                    end,
                    -- Without a route provider a route is the game's exit or portal (Supertracker.lua):
                    -- then only that one is listed, under the exit's name, and a saved TRANSITION shows as it.
                    values = function()
                        if routeProviders() then
                            return { TARGET = "The target itself", TRANSITION = "The game's next exit or portal", ROUTE = "A route" }
                        end
                        return { TARGET = "The target itself", ROUTE = "The game's next exit or portal" }
                    end,
                    sorting = function()
                        if routeProviders() then
                            return { "TARGET", "TRANSITION", "ROUTE" }
                        end
                        return { "TARGET", "ROUTE" }
                    end,
                    width = 1.5,
                    order = 64,
                    get = function(info)
                        local value = Addon.db.profile[info[#info]]
                        if value == "TRANSITION" and not routeProviders() then
                            return "ROUTE"
                        end
                        return value
                    end,
                    set = function(info, value)
                        Addon.db.profile[info[#info]] = value
                        resetRoute("game")
                        resolveSuperTrackedTarget("OPTIONS")
                    end,
                },
                -- shared by the game's target and TomTom's arrow (Markers/Route.lua)
                RouteProvider = {
                    type = "select",
                    name = "Route provider",
                    desc = "Choose which loaded addon plans your route.",
                    values = function() return routeProviders() or {} end,
                    width = 1,
                    order = 65,
                    disabled = function()
                        return not routeProviders() or not (Options.OtherZonePointer == "ROUTE" or TomTom and Options.TomTomRoute)
                    end,
                    set = function(info, value)
                        Addon.db.profile[info[#info]] = value
                        resetRoute("game")
                        resetRoute("tomtom")
                        resolveSuperTrackedTarget("OPTIONS")
                        reapplyTomTomTarget()
                    end,
                },
                HideFar = {
                    type = "toggle",
                    name = "Hide pointers to other continents",
                    desc = "Hide pointers when their destination is on another continent. A route can still point to a local stop.",
                    width = 1.5,
                    order = 66,
                },
                HeaderHere = { type = "header", order = 70, name = "When you're there" },
                HereShow = {
                    type = "toggle",
                    name = "Show when you're there",
                    desc = "When you get close or enter the tracked quest area, the pointer shows your chosen effect. If Arrival time is visible, the text below or the quest area message replaces it. Distance stays visible.\n\nUp close, the pointer holds its direction and no longer stays at the edge.",
                    width = 1.5,
                    order = 71,
                },
                HereYards = {
                    type = "range",
                    name = "Close enough (yards)",
                    desc = "How close to the target counts as being there.",
                    min = 3, max = 50, step = 1,
                    width = 1.5,
                    order = 72,
                    disabled = function() return not Addon.db.profile.HereShow end,
                },
                HereEffect = {
                    type = "select",
                    name = "Effect on the pointer",
                    values = { NONE = "None", RING = "Pulsing ring", CHECK = "Check mark" },
                    sorting = { "NONE", "RING", "CHECK" },
                    width = 1.5,
                    order = 73,
                    disabled = function() return not Addon.db.profile.HereShow end,
                },
                HereEffectColor = {
                    type = "color",
                    name = "Ring color",
                    hasAlpha = true,
                    width = 1.5,
                    order = 74,
                    disabled = function() return not Addon.db.profile.HereShow or Addon.db.profile.HereEffect ~= "RING" end,
                    get = function(info)
                        local c = Options[info[#info]]
                        return c.r, c.g, c.b, c.a
                    end,
                    set = function(info, r, g, b, a)
                        local c = Options[info[#info]]
                        c.r, c.g, c.b, c.a = r, g, b, a
                        Addon:UpdateHUDSettings()
                    end,
                },
                HereText = {
                    type = "input",
                    name = "Text when close",
                    desc = "Shown in place of the arrival time when you are close to the target.",
                    width = 1.5,
                    order = 75,
                    disabled = function() return not Addon.db.profile.HereShow end,
                },
                HereAreaText = {
                    type = "input",
                    name = "Text inside a quest area",
                    arg = { needs = { "TrackedTarget", "Route", "HereShow" } }, -- (for the search)
                    desc = "Replaces Arrival time inside the tracked quest area. If you're also close enough to the target, Text when close takes priority.",
                    width = 1.5,
                    order = 76,
                    disabled = function() return not Addon.db.profile.HereShow or not glowAvailable() end,
                },
                AreaDistanceGlyph = {
                    type = "select",
                    arg = { findChoices = true },
                    name = "Sign before the distance",
                    desc = "Outside the quest area, distance is measured to its edge. Inside, it switches to the quest location. This symbol marks the change.",
                    values = function()
                        local values = {}
                        for key, glyph in pairs(areaDistanceGlyphs) do
                            local sign = (glyph.texture or glyph.text) and areaDistanceGlyphText(key) or nil
                            values[key] = sign and (sign .. "  " .. glyph.name) or glyph.name
                        end
                        return values
                    end,
                    sorting = areaDistanceGlyphOrder,
                    width = 1.5,
                    order = 77,
                    disabled = function() return not glowAvailable() end, -- (the game doesn't tell the area)
                },
                AreaDistanceGlyphCustom = {
                    type = "input",
                    name = "Custom sign",
                    desc = "Any text, for example a letter or a character your font has. Shown with \"Custom\" above.",
                    width = 1.5,
                    order = 78,
                    disabled = function() return Addon.db.profile.AreaDistanceGlyph ~= "CUSTOM" or not glowAvailable() end,
                },
            },
        },
        Pointers = {
            type = "group",
            order = 100,
            name = "Pointers",
            childGroups = "select",
            -- (our own window: a setting chooses the type, see OptionsLayout.lua; first the plain quest)
            arg = { chooser = true, firstTab = questPointerIdent .. Enum.QuestClassification.Normal },
            args = {}, -- a group per pointer type, with its own get and set (ConstructDefaultsAndOptions)
        },
    },
}

-- The pages of other addons
TrackingOption = {
    type = "group",
    order = 20,
    name = "Addons",
    get = function(info)
        return Addon.db.profile[info[#info]]
    end,
    set = function(info, value)
        Addon.db.profile[info[#info]] = value
        Addon:UpdateHUDSettings()
    end,
    args = {},
}

-- Options of one marker text (distance, time to arrive, title): header, show, vertical adjustment
-- and custom font. 'key' is the option name part (e.g. "QuestieDistance"), 'show' the name of
-- its Show option (e.g. "QuestieShowDistance").
local function markerTextOptions(args, key, show, header, order)
    local function noCustomFont() return not Options[key .. "CustomFont"] end
    args["Header" .. key] = { type = "header", order = order, name = header, arg = { switch = show } }
    args[show] = { type = "toggle", order = order + 10, name = "Show" }
    args[key .. "Offset"] = { type = "range", order = order + 20, name = "Vertical adjustment", min = -20, max = 20, step = 0.5 }
    args[key .. "CustomFont"] = { type = "toggle", order = order + 30, name = "Use custom font" }
    args[key .. "Font"] = {
        type = "select", order = order + 40, name = "Font", width = 1,
        dialogControl = "LSM30_Font", values = AceGUIWidgetLSMlists['font'], disabled = noCustomFont,
    }
    args[key .. "FontSize"] = { type = "range", order = order + 50, name = "Size", width = 3/4, min = 2, max = 36, step = 0.5, disabled = noCustomFont }
    args[key .. "FontFlags"] = {
        type = "select", order = order + 60, name = "Outline", width = 3/4,
        values = { [""] = "None", ["OUTLINE"] = "Normal", ["THICKOUTLINE"] = "Thick" }, disabled = noCustomFont,
    }
    args[key .. "FontColor"] = {
        type = "color", order = order + 70, name = "Color", width = 1/2, hasAlpha = true, disabled = noCustomFont,
        get = function(info)
            local color = Addon.db.profile[info[#info]]
            return color.r, color.g, color.b, color.a
        end,
        set = function(info, r, g, b, a)
            local color = Addon.db.profile[info[#info]]
            color.r, color.g, color.b, color.a = r, g, b, a
            Addon:UpdateHUDSettings()
        end,
    }
end

-- Filter tab of the minimap icons: one row per icon type (show + any distance), and a box for
-- each type with options of its own. The values are kept in POITrackFilter / POITrackWholeZone.
local ANY_DISTANCE_DESC = "Ignore the scanning radius for these icons. The game may list flight points for the entire continent."

-- a checkbox for one entry of the POITrackFilter or POITrackWholeZone table (arg.store: where its value
-- is, for the search)
--   shownWith  key in POITrackFilter that has to be on for this one to mean anything
local function filterToggle(order, name, desc, tableName, key, width, shownWith)
    return {
        type = "toggle",
        order = order,
        name = name,
        desc = desc,
        width = width,
        arg = { store = tableName, storeKey = key },
        disabled = shownWith and function() return not Addon.db.profile.POITrackFilter[shownWith] end or nil,
        get = function() return Addon.db.profile[tableName][key] or false end,
        set = function(_, value)
            Addon.db.profile[tableName][key] = value
            Addon:UpdateHUDSettings()
        end,
    }
end

-- icon types without options of their own, in the order shown
local placeTypes = {
    { poiTypeEnum.HUB, "Hubs (cities, towns)" },
    { poiTypeEnum.EVENT, "Events" },
    { poiTypeEnum.DELVE, "Delves" },
    { poiTypeEnum.INSTANCE, "Dungeons and raids" },
    { poiTypeEnum.PORTAL, "Teleports" },
    { poiTypeEnum.LINK, "Links (shortcuts, paths)" },
    { poiTypeEnum.RACE, "Dragonriding races" },
    { poiTypeEnum.VIGNETTE, "Vignettes (rares, treasures)" },
    { poiTypeEnum.OTHER, "Other places" },
}

local placeArgs = {}
for index, place in ipairs(placeTypes) do
    local key, label = place[1], place[2]
    placeArgs[key .. "Show"] = filterToggle(index * 10, label, nil, "POITrackFilter", key, 1.2)
    local anyDistance = filterToggle(index * 10 + 1, "Any distance", ANY_DISTANCE_DESC, "POITrackWholeZone", key, 0.9, key)
    -- (beside its place, not under it; the search says which place it is for)
    anyDistance.arg.flat, anyDistance.arg.section = true, label
    placeArgs[key .. "AnyDistance"] = anyDistance
    placeArgs[key .. "Break"] = { type = "description", order = index * 10 + 2, name = "", width = "full" }
end

local poiTrackFilterArgs = {
    FilterDescription = {
        type = "description",
        order = 0,
        name = "Choose which icons are shown on the compass.",
        fontSize = "medium",
        width = "full",
    },
    Places = {
        type = "group",
        order = 10,
        name = "Places",
        args = placeArgs,
    },
    FlightPoints = {
        type = "group",
        order = 20,
        name = "Flight points",
        args = {
            Show = filterToggle(1, "Show", "Flight points of your faction.", "POITrackFilter", poiTypeEnum.TAXI, 0.5),
            AnyDistance = filterToggle(2, "Any distance", ANY_DISTANCE_DESC, "POITrackWholeZone", poiTypeEnum.TAXI, 0.8, poiTypeEnum.TAXI),
            Closest = filterToggle(3, "Only the closest one", nil, "POITrackFilter", poiTypeEnum.TAXI .. "_min", 1.0, poiTypeEnum.TAXI),
        },
    },
    WorldQuests = {
        type = "group",
        order = 30,
        name = "World quests",
        args = {
            POITrackWQFilter = {
                type = "select",
                order = 1,
                name = "Show",
                width = 1.0,
                arg = { findChoices = true },
                values = function() return getPOIFrackWQFilter() end,
                -- (a choice whose addon isn't loaded counts as All, Markers/POI.lua)
                get = function()
                    local value = Options.POITrackWQFilter
                    return getPOIFrackWQFilter()[value] and value or "All"
                end,
            },
            POITrackWQWholeZone = {
                type = "toggle",
                order = 2,
                name = "Any distance",
                desc = ANY_DISTANCE_DESC,
                width = 0.9,
                disabled = function() return Options.POITrackWQFilter == "None" end,
            },
        },
    },
    Quests = {
        type = "group",
        order = 15,
        name = "Quests",
        desc = "Quests from your quest log.",
        args = {
            QuestsDescription = {
                type = "description",
                order = 0,
                name = "Quests from your quest log that have a place on the current map: the objective area, or the turn-in when complete.",
                width = "full",
            },
            Show = filterToggle(1, "Show", "Quests from your quest log that have a place on the current map.", "POITrackFilter", poiTypeEnum.QUEST, 0.5),
            AnyDistance = filterToggle(2, "Any distance", ANY_DISTANCE_DESC, "POITrackWholeZone", poiTypeEnum.QUEST, 0.8, poiTypeEnum.QUEST),
            POITrackQuestCurrentZone = {
                type = "toggle",
                order = 3,
                name = "Only this zone",
                desc = "Limit quests to your current zone. Turn this off to include nearby areas shown on the same map, such as Stormwind in Elwynn Forest.",
                width = 1.0,
            },
            POITrackQuestWhich = {
                type = "select",
                order = 4,
                name = "Progress",
                desc = "Show all quests, only the ones still in progress, or only the ones ready to turn in.",
                width = 1.0,
                values = { both = "All", active = "In progress", complete = "Ready to turn in" },
                sorting = { "both", "active", "complete" },
            },
            QuestsSpacer = { type = "description", order = 4.5, name = "", width = 0.15 },
            POITrackQuestIcon = {
                type = "select",
                order = 5,
                name = "Icon",
                desc = "\"Like the tracked target\" uses the pointer icon for each quest type. \"Game quest icons\" uses the game's quest markers.",
                width = 1.0,
                values = { pointer = "Like the tracked target", game = "Game quest icons" },
                sorting = { "pointer", "game" },
            },
        },
    },
}

-- The Tracking key page: the key tracks the faced minimap icon, or a marker of a source with
-- "Track with the key" (on the source's own page).

SupertrackKeybindOptions = {
    type = "group",
    order = 30,
    name = "Tracking key",
    args = {
        POITrackWaypointNote = {
            type = "description",
            order = 9,
            name = "|cnACCOUNT_WIDE_FONT_COLOR:Press the key to track the marker you face. Press it again while facing the same marker to stop tracking it. For markers the game can't track directly, CompassHUD tries to place a map pin.|r\n\n",
            fontSize = "medium",
        },
        POITrackKeyBinding = {
            order = 10,
            type = "keybinding",
            name = BINDING_NAME_COMPASSHUD_SUPERTRACK,
            desc = "Click, then press the key you want. Esc cancels. The x next to the key clears it. A second key set in the game's key bindings isn't changed here.",
            width = "full",
            get = function()
                return GetBindingKey("COMPASSHUD_SUPERTRACK")
            end,
            -- a key that does something else already: only after asking
            confirm = function(_, key)
                local action = key and key ~= "" and not InCombatLockdown() and GetBindingAction(key)
                if not action or action == "" or action == "COMPASSHUD_SUPERTRACK" then return false end
                return ("%s is already used for \"%s\". Use it to track the marker you face instead?"):format(
                    GetBindingText(key) or key, GetBindingName(action) or action)
            end,
            set = function(_, key)
                -- bindings can't be changed in combat
                if InCombatLockdown() then
                    UIErrorsFrame:AddMessage("Keybinds can't be changed in combat.", 1, 0.1, 0.1)
                    return
                end
                -- only the key shown here (get): the game can have a second one, which stays
                local oldKey = GetBindingKey("COMPASSHUD_SUPERTRACK")
                -- the new key first: if the game refuses it, the old one stays
                if key and key ~= "" and not SetBinding(key, "COMPASSHUD_SUPERTRACK") then
                    UIErrorsFrame:AddMessage("The game doesn't allow this key: " .. key, 1, 0.1, 0.1)
                    return
                end
                if oldKey and oldKey ~= key then SetBinding(oldKey) end
                -- without this the change is lost at logout
                SaveBindings(GetCurrentBindingSet())
            end,
        },
        SupertrackDegrees = {
            type = "range",
            order = 15,
            name = "Facing angle",
            desc = "Set how many degrees to either side count as in front of you. The key stays within the compass's field of view.",
            min = 1,
            max = 180,
            softMax = 90,
            step = 1,
        },
        SupertrackSourcesDesc = {
            type = "description",
            order = 20,
            name = function()
                return "The key picks the marker closest to the direction you're facing. Minimap icons count automatically."
                    .. (anyAddonPage() and " For addon markers, turn on \"Track with the key\" on the addon's page." or "")
            end,
            width = "full",
        },
        HeaderPOITrackTexture = {
            type = "header",
            order = 108,
            name = "Pins made with this key"
        },
        POITrackTextureNote = {
            type = "description",
            order = 109,
            name = "|cnACCOUNT_WIDE_FONT_COLOR:These settings apply only to map pins placed with the tracking key. Other targets use their own pointer settings.|r\n\n",
            fontSize = "medium",
        },
        POITrackWorldmapTexture = {
            type = "toggle",
            order = 110,
            name = "Use the marker's own icon",
            desc = "The pin's pointer on the compass shows the icon of the marker you tracked instead of the default diamond.",
        },
        POITrackSTRetexture = {
            type = "toggle",
            order = 120,
            name = "Use this icon on the waypoint diamond",
            desc = "The game's own mark for the pin in the world shows the same icon as the pointer.",
        },
        POITrackWaypointRoundIcons = {
            type = "toggle",
            order = 130,
            name = "Round icons",
            desc = "Show square icons, such as items and spells, in a circular frame when using the marker's own icon.",
            disabled = function() return not Options.POITrackWorldmapTexture end,
        },
    },
}

GroupOptions = {
    type = "group",
    order = 110,
    name = "Party/Raid",
    childGroups = "tab",
    args = {
        Settings = {
            type = "group",
            order = 10,
            name = "General",
            args = {
                ModuleDescription = {
                    type = "description",
                    order = 0,
                    name = "|cnACCOUNT_WIDE_FONT_COLOR:Shows where the members of your party or raid are, with their names.|r",
                    fontSize = "medium",
                },
                GroupAlert = {
                    type = "description",
                    name = WARNING_COLOR .. "The compass hides in instances where the game can't report which way you're facing.|r",
                    fontSize = "medium",
                    image = "Interface/EncounterJournal/UI-EJ-WarningTextIcon",
                    order = 1,
                },
                GroupShowParty = {
                    type = "toggle",
                    name = "Show markers for party members",
                    width = "full",
                    order = 10,
                    set = function(info, value)
                        Addon.db.profile[info[#info]] = value
                        Addon:HideGroupIcons()
                        Addon:UpdateHUDSettings()
                    end,
                },
                -- narrow empty spacer: indents the full-name toggle under its "Show markers" toggle
                IndentGroupPartyFullName = {
                    type = "description", order = 14, name = "", width = 0.15,
                    hidden = function() return not IS_FOREVER end,
                },
                GroupPartyFullName = {
                    type = "toggle",
                    name = "Party members' full names",
                    desc = "Include surnames. Turn this off to show first names only.",
                    width = 1.5,
                    order = 15,
                    hidden = function() return not IS_FOREVER end,
                    disabled = function() return not Addon.db.profile.GroupShowParty end,
                },
                GroupShowRaid = {
                    type = "toggle",
                    name = "Show markers for raid members",
                    width = "full",
                    order = 20,
                    set = function(info, value)
                        Addon.db.profile[info[#info]] = value
                        Addon:HideGroupIcons()
                        Addon:UpdateHUDSettings()
                    end,
                },
                IndentGroupRaidFullName = {
                    type = "description", order = 24, name = "", width = 0.15,
                    hidden = function() return not IS_FOREVER end,
                },
                GroupRaidFullName = {
                    type = "toggle",
                    name = "Raid members' full names",
                    desc = "Include surnames. Turn this off to show first names only.",
                    width = 1.5,
                    order = 25,
                    hidden = function() return not IS_FOREVER end,
                    disabled = function() return not Addon.db.profile.GroupShowRaid end,
                },
                BlankGroupStayArrow = { type = "description", order = 29, fontSize = "small",name = "",width = "full", },
                GroupStay = {
                    type = "toggle",
                    name = "Party and raid stay at the compass's edge",
                    desc = "Keep party and raid markers at the nearest compass edge when members are outside your field of view.",
                    width = "full",
                    order = 30,
                },
                GroupInterval = {
                    type = "range",
                    order = 40,
                    name = "Update throttle",
                    desc = "Choose how many compass updates to wait between position checks. At the default 60 updates per second, a value of 6 checks positions 10 times per second. Change Update frequency on General.",
                    width = "full",
                    min = 1,
                    max = 100,
                    softMin = 1,
                    softMax = 60,
                    step = 1,
                },
            },
        },
        GroupMarkers = {
            type = "group",
            order = 100,
            name = "Member icons",
            args = {
                HeaderGroupTexture = { type = "header", order = 100, name = "Group member on the same map", },
                GroupOffset = {
                    type = "range",
                    order = 100,
                    name = "Vertical adjustment",
                    desc = VERTICAL_SIDE_DESC,
                    width = "full",
                    min = -64,
                    max = 64,
                    step = 1,
                },
                GroupTexturePreview = {
                    type = "description",
                    order = 110,
                    name = "",
                    width = 1/6,
                    image = function()
                        local atlasID = Addon.db.profile.GroupTexture
                        if atlasID then
                            return getAtlasTexture(atlasID)
                        end
                        return nil
                    end,
                    imageWidth = 24,
                    imageHeight = 24,
                    imageCoords = function()
                        local atlasID = Addon.db.profile.GroupTexture
                        if atlasID then
                            return getAtlasCoords(atlasID)
                        end
                    end
                },
                GroupTexture = {
                    type = "select",
                    order = 120,
                    name = "Icon",
                    arg = { icons = true },
                    values = function() return getPointerAtlasIDs(Options.GroupTexture) end,
                    sorting = function() return getSortedPointerAtlasIDKeys(Options.GroupTexture) end,
                    set = function(info, value)
                        Addon.db.profile[info[#info]] = value
                        local texture = getPointerTextureByAtlasID(value)
                        Addon.db.profile.GroupScale = texture and texture.textureScale or 1
                        Addon.db.profile.GroupRotate = (texture and texture.textureRotate) and 1 or -1
                        Addon:HideGroupIcons()
                        Addon:UpdateHUDSettings()
                    end,
                },
                GroupScale = {
                    type = "range",
                    name = "Scale",
                    order = 130,
                    min = 0.01,
                    max = 5,
                    softMin = 0.2,
                    softMax = 3,
                    step = 0.01,
                    bigStep = 0.05,
                    isPercent = true,
                },
                GroupTextureCustom = {
                    type = "input",
                    order = 140,
                    name = "Custom icon (atlas ID)",
                    desc = "Enter the game's atlas name for the icon you want to use.",
                    width = "full",
                    get = function()
                        return Addon.db.profile.GroupTexture
                    end,
                    set = function(_, value)
                        Addon.db.profile.GroupTexture = value
                        Addon:HideGroupIcons()
                        Addon:UpdateHUDSettings()
                    end,
                },
                GroupRotate = {
                    type = "toggle",
                    order = 150,
                    name = "Edge rotation",
                    desc = "Flip the icon above the compass and rotate it 90° at the edge.",
                    get = function(info)
                        return Addon.db.profile[info[#info]] and Addon.db.profile[info[#info]] > 0
                    end,
                    set = function(info, value)
                        Addon.db.profile[info[#info]] = value and 1 or -1
                    end,
                },
                HeaderGroupShowAllZones = {
                    type = "header",
                    order = 200,
                    name = "Group member on another map",
                    arg = { switch = "GroupShowAllZones" },
                },
                DescGroupShowAllZone = {
                    type = "description",
                    order = 200.1,
                    name = "|cnACCOUNT_WIDE_FONT_COLOR:Markers for members on another continent, underground or beyond a portal may point in the wrong direction.|r"
                },
                GroupShowAllZones = {
                    type = "toggle",
                    name = "Show marker",
                    order = 201,
                },
                GroupZoneDesaturate = {
                    type = "toggle",
                    name = "Desaturate marker",
                    order = 202,
                    disabled = function() return not Addon.db.profile.GroupShowAllZones end,
                },
                GroupZoneOffset = {
                    type = "range",
                    order = 203,
                    name = "Vertical adjustment",
                    desc = VERTICAL_SIDE_DESC,
                    min = -64,
                    max = 64,
                    step = 1,
                    disabled = function() return not Addon.db.profile.GroupShowAllZones end,
                },
                GroupZoneTransparency = {
                    type = "range",
                    name = "Marker opacity",
                    order = 204,
                    min = 0.01,
                    max = 1,
                    softMin = 0.1,
                    softMax = 1,
                    step = 0.01,
                    bigStep = 0.05,
                    isPercent = true,
                    disabled = function() return not Addon.db.profile.GroupShowAllZones end,
                },
                BlankGroupZoneTexturePreview = { type = "description", order = 209, fontSize = "small",name = "",width = "full", },
                GroupZoneTexturePreview = {
                    type = "description",
                    order = 210,
                    name = "",
                    width = 1/6,
                    image = function()
                        local atlasID = Addon.db.profile.GroupZoneTexture
                        if atlasID then
                            return getAtlasTexture(atlasID)
                        end
                        return nil
                    end,
                    imageWidth = 24,
                    imageHeight = 24,
                    imageCoords = function()
                        local atlasID = Addon.db.profile.GroupZoneTexture
                        if atlasID then
                            return getAtlasCoords(atlasID)
                        end
                    end
                },
                GroupZoneTexture = {
                    type = "select",
                    order = 220,
                    name = "Icon",
                    arg = { icons = true },
                    values = function() return getPointerAtlasIDs(Options.GroupZoneTexture) end,
                    sorting = function() return getSortedPointerAtlasIDKeys(Options.GroupZoneTexture) end,
                    set = function(info, value)
                        Addon.db.profile[info[#info]] = value
                        local texture = getPointerTextureByAtlasID(value)
                        Addon.db.profile.GroupZoneScale = texture and texture.textureScale or 1
                        Addon.db.profile.GroupZoneRotate = (texture and texture.textureRotate) and 1 or -1
                        Addon:HideGroupIcons()
                        Addon:UpdateHUDSettings()
                    end,
                    disabled = function() return not Addon.db.profile.GroupShowAllZones end,
                },
                GroupZoneScale = {
                    type = "range",
                    name = "Scale",
                    order = 230,
                    min = 0.01,
                    max = 5,
                    softMin = 0.2,
                    softMax = 3,
                    step = 0.01,
                    bigStep = 0.05,
                    isPercent = true,
                    disabled = function() return not Addon.db.profile.GroupShowAllZones end,
                },
                GroupZoneTextureCustom = {
                    type = "input",
                    order = 240,
                    name = "Custom icon (atlas ID)",
                    desc = "Enter the game's atlas name for the icon you want to use.",
                    width = "full",
                    get = function()
                        return Addon.db.profile.GroupZoneTexture
                    end,
                    set = function(_, value)
                        Addon.db.profile.GroupZoneTexture = value
                        Addon:HideGroupIcons()
                        Addon:UpdateHUDSettings()
                    end,
                    disabled = function() return not Addon.db.profile.GroupShowAllZones end,
                },
                GroupZoneRotate = {
                    type = "toggle",
                    order = 250,
                    name = "Edge rotation",
                    desc = "Flip the icon above the compass and rotate it 90° at the edge.",
                    get = function(info)
                        return Addon.db.profile[info[#info]] and Addon.db.profile[info[#info]] > 0
                    end,
                    set = function(info, value)
                        Addon.db.profile[info[#info]] = value and 1 or -1
                    end,
                    disabled = function() return not Addon.db.profile.GroupShowAllZones end,
                },
            },
        },
        GroupTexts = {
            type = "group",
            order = 200,
            name = "Texts",
            childGroups = "tab",
            args = {
                Party = {
                    type = "group",
                    order = 10,
                    name = "Party",
                    args = {
                        GroupPartyNameShow = {
                            type = "toggle",
                            order = 20,
                            name = "Show",
                        },
                        GroupPartyNameOffset = {
                            type = "range",
                            order = 30,
                            name = "Vertical adjustment",
                            min = -20,
                            max = 20,
                            step = 0.5,
                            disabled = function() return not Addon.db.profile.GroupPartyNameShow end,
                        },
                        HeaderGroupPartyBorderBackground = { type = "header", order = 39, name = "Border and Background", },
                        GroupPartyNameBorder = {
                            type = "select",
                            order = 40,
                            width = 1,
                            name = "Border",
                            dialogControl = "LSM30_Border",
                            values = AceGUIWidgetLSMlists.border,
                            disabled = function() return not Addon.db.profile.GroupPartyNameShow end,
                        },
                        GroupPartyNameBorderThickness = {
                            type = "range",
                            order = 45,
                            name = "Border thickness",
                            width = 1,
                            min = 1,
                            max = 24,
                            step = 0.5,
                            disabled = noTexture("GroupPartyNameBorder", noPartyName),
                        },
                        BlankGroupPartyNameBorderColor = { type = "description", order = 49, fontSize = "small",name = "",width = "full", },
                        GroupPartyNameBorderClass = {
                            type = "toggle",
                            order = 50,
                            name = "Border in class color",
                            width = 1,
                            disabled = noTexture("GroupPartyNameBorder", noPartyName),
                        },
                        GroupPartyNameBorderColor = {
                            type = "color",
                            order = 55,
                            name = "Border color",
                            width = 1,
                            hasAlpha = true,
                            get = function(info)
                                return Addon.db.profile[info[#info]].r, Addon.db.profile[info[#info]].g, Addon.db.profile[info[#info]].b, Addon.db.profile[info[#info]].a
                            end,
                            set = function (info, r, g, b, a)
                                Addon.db.profile[info[#info]].r = r
                                Addon.db.profile[info[#info]].g = g
                                Addon.db.profile[info[#info]].b = b
                                Addon.db.profile[info[#info]].a = a
                                Addon:UpdateHUDSettings()
                            end,
                            disabled = noTexture("GroupPartyNameBorder", function() return noPartyName() or Options.GroupPartyNameBorderClass end),
                        },
                        BlankGroupPartyNameBackground = { type = "description", order = 69, fontSize = "small",name = "",width = "full", },
                        GroupPartyNameBackground = {
                            type = "select",
                            order = 70,
                            name = "Background",
                            width = 1,
                            dialogControl = "LSM30_Background",
                            values = AceGUIWidgetLSMlists['background'],
                            disabled = function() return not Addon.db.profile.GroupPartyNameShow end,
                        },
                        BlankGroupPartyNameBackgroundColor = { type = "description", order = 74, fontSize = "small",name = "",width = "full", },
                        GroupPartyNameBackgroundClass = {
                            type = "toggle",
                            order = 75,
                            name = "Background in class color",
                            width = 1,
                            disabled = noTexture("GroupPartyNameBackground", noPartyName),
                        },
                        GroupPartyNameBackgroundColor = {
                            type = "color",
                            order = 80,
                            name = "Background color",
                            width = 1,
                            hasAlpha = true,
                            get = function(info)
                                return Addon.db.profile[info[#info]].r, Addon.db.profile[info[#info]].g, Addon.db.profile[info[#info]].b, Addon.db.profile[info[#info]].a
                            end,
                            set = function (info, r, g, b, a)
                                Addon.db.profile[info[#info]].r = r
                                Addon.db.profile[info[#info]].g = g
                                Addon.db.profile[info[#info]].b = b
                                Addon.db.profile[info[#info]].a = a
                                Addon:UpdateHUDSettings()
                            end,
                            disabled = noTexture("GroupPartyNameBackground", function() return noPartyName() or Options.GroupPartyNameBackgroundClass end),
                        },
                        BlankGroupPartyNameCornerRadius = { type = "description", order = 84, fontSize = "small",name = "",width = "full", },
                        GroupPartyNameCornerRadius = {
                            type = "range",
                            order = 85,
                            name = "Rounded corners",
                            desc = "Set the corner radius in pixels. Use 0 for square corners. Rounded corners use a solid border in the selected color.",
                            width = 1,
                            min = 0,
                            max = 16,
                            step = 1,
                            disabled = noBox("GroupPartyName", noPartyName),
                        },
                        HeaderGroupPartyFont = { type = "header", order = 89, name = "Font", },
                        GroupPartyNameClassColor = {
                            type = "toggle",
                            order = 90,
                            name = "Use class color",
                            disabled = function() return not Addon.db.profile.GroupPartyNameShow end,
                        },
                        GroupPartyNameFontColor = {
                            type = "color",
                            order = 100,
                            name = "Custom color",
                            hasAlpha = true,
                            get = function(info)
                                local color = Addon.db.profile[info[#info]]
                                return color.r, color.g, color.b, color.a
                            end,
                            set = function (info, r, g, b, a)
                                local color = Addon.db.profile[info[#info]]
                                color.r = r
                                color.g = g
                                color.b = b
                                color.a = a
                                Addon:UpdateHUDSettings()
                            end,
                            disabled = function() return not Addon.db.profile.GroupPartyNameShow or Addon.db.profile.GroupPartyNameClassColor end,
                        },
                        BlankGroupPartyCustomFont = { type = "description", order = 109, fontSize = "small",name = "",width = "full", },
                        GroupPartyNameCustomFont = {
                            type = "toggle",
                            order = 110,
                            name = "Use custom font",
                            disabled = function() return not Addon.db.profile.GroupPartyNameShow end,
                        },
                        BlankGroupPartyNameCustomFontName = { type = "description", order = 119, fontSize = "small",name = "",width = "full", },
                        GroupPartyNameFont = {
                            type = "select",
                            order = 120,
                            name = "Font",
                            width = 3/4,
                            dialogControl = "LSM30_Font",
                            values = AceGUIWidgetLSMlists['font'],
                            disabled = function() return not Addon.db.profile.GroupPartyNameShow or not Addon.db.profile.GroupPartyNameCustomFont end,
                        },
                        GroupPartyNameFontSize = {
                            type = "range",
                            order = 130,
                            name = "Size",
                            width = 3/4,
                            min = 2,
                            max = 36,
                            step = 0.5,
                            disabled = function() return not Addon.db.profile.GroupPartyNameShow or not Addon.db.profile.GroupPartyNameCustomFont end,
                        },
                        GroupPartyNameFontFlags = {
                            type = "select",
                            order = 140,
                            name = "Outline",
                            width = 3/4,
                            values = {
                                [""] = "None",
                                ["OUTLINE"] = "Normal",
                                ["THICKOUTLINE"] = "Thick",
                            },
                            disabled = function() return not Addon.db.profile.GroupPartyNameShow or not Addon.db.profile.GroupPartyNameCustomFont end,
                        },
                    },
                },
                Raid = {
                    type = "group",
                    order = 20,
                    name = "Raid",
                    args = {
                        GroupRaidNameShow = {
                            type = "toggle",
                            order = 220,
                            name = "Show",
                        },
                        GroupRaidNameOffset = {
                            type = "range",
                            order = 230,
                            name = "Vertical adjustment",
                            min = -20,
                            max = 20,
                            step = 0.5,
                            disabled = function() return not Addon.db.profile.GroupRaidNameShow end,
                        },
                        HeaderGroupRaidNameShow = { type = "header", order = 239, name = "Border and Background", },
                        GroupRaidNameBorder = {
                            type = "select",
                            order = 240,
                            name = "Border",
                            width = 1,
                            dialogControl = "LSM30_Border",
                            values = AceGUIWidgetLSMlists.border,
                            disabled = function() return not Addon.db.profile.GroupRaidNameShow end,
                        },
                        GroupRaidNameBorderThickness = {
                            type = "range",
                            order = 245,
                            name = "Border thickness",
                            width = 1,
                            min = 1,
                            max = 24,
                            step = 0.5,
                            disabled = noTexture("GroupRaidNameBorder", noRaidName),
                        },
                        BlankGroupRaidNameBorderColor = { type = "description", order = 249, fontSize = "small",name = "",width = "full", },
                        GroupRaidNameBorderClass = {
                            type = "toggle",
                            order = 250,
                            name = "Border in class color",
                            width = 1,
                            disabled = noTexture("GroupRaidNameBorder", noRaidName),
                        },
                        GroupRaidNameBorderColor = {
                            type = "color",
                            order = 255,
                            name = "Border color",
                            width = 1,
                            hasAlpha = true,
                            get = function(info)
                                return Addon.db.profile[info[#info]].r, Addon.db.profile[info[#info]].g, Addon.db.profile[info[#info]].b, Addon.db.profile[info[#info]].a
                            end,
                            set = function (info, r, g, b, a)
                                Addon.db.profile[info[#info]].r = r
                                Addon.db.profile[info[#info]].g = g
                                Addon.db.profile[info[#info]].b = b
                                Addon.db.profile[info[#info]].a = a
                                Addon:UpdateHUDSettings()
                            end,
                            disabled = noTexture("GroupRaidNameBorder", function() return noRaidName() or Options.GroupRaidNameBorderClass end),
                        },
                        BlankGroupRaidNameBackground = { type = "description", order = 269, fontSize = "small",name = "",width = "full", },
                        GroupRaidNameBackground = {
                            type = "select",
                            order = 270,
                            name = "Background",
                            width = 1,
                            dialogControl = "LSM30_Background",
                            values = AceGUIWidgetLSMlists['background'],
                            disabled = function() return not Addon.db.profile.GroupRaidNameShow end,
                        },
                        BlankGroupRaidNameBackgroundColor = { type = "description", order = 274, fontSize = "small",name = "",width = "full", },
                        GroupRaidNameBackgroundClass = {
                            type = "toggle",
                            order = 275,
                            name = "Background in class color",
                            width = 1,
                            disabled = noTexture("GroupRaidNameBackground", noRaidName),
                        },
                        GroupRaidNameBackgroundColor = {
                            type = "color",
                            order = 280,
                            name = "Background color",
                            width = 1,
                            hasAlpha = true,
                            get = function(info)
                                return Addon.db.profile[info[#info]].r, Addon.db.profile[info[#info]].g, Addon.db.profile[info[#info]].b, Addon.db.profile[info[#info]].a
                            end,
                            set = function (info, r, g, b, a)
                                Addon.db.profile[info[#info]].r = r
                                Addon.db.profile[info[#info]].g = g
                                Addon.db.profile[info[#info]].b = b
                                Addon.db.profile[info[#info]].a = a
                                Addon:UpdateHUDSettings()
                            end,
                            disabled = noTexture("GroupRaidNameBackground", function() return noRaidName() or Options.GroupRaidNameBackgroundClass end),
                        },
                        BlankGroupRaidNameCornerRadius = { type = "description", order = 284, fontSize = "small",name = "",width = "full", },
                        GroupRaidNameCornerRadius = {
                            type = "range",
                            order = 285,
                            name = "Rounded corners",
                            desc = "Set the corner radius in pixels. Use 0 for square corners. Rounded corners use a solid border in the selected color.",
                            width = 1,
                            min = 0,
                            max = 16,
                            step = 1,
                            disabled = noBox("GroupRaidName", noRaidName),
                        },
                        HeaderGroupPartyFont = { type = "header", order = 289, name = "Font", },
                        GroupRaidNameClassColor = {
                            type = "toggle",
                            order = 290,
                            name = "Use class color",
                            disabled = function() return not Addon.db.profile.GroupRaidNameShow end,
                        },
                        GroupRaidNameFontColor = {
                            type = "color",
                            order = 300,
                            name = "Custom color",
                            hasAlpha = true,
                            get = function(info)
                                local color = Addon.db.profile[info[#info]]
                                return color.r, color.g, color.b, color.a
                            end,
                            set = function (info, r, g, b, a)
                                local color = Addon.db.profile[info[#info]]
                                color.r = r
                                color.g = g
                                color.b = b
                                color.a = a
                                Addon:UpdateHUDSettings()
                            end,
                            disabled = function() return not Addon.db.profile.GroupRaidNameShow or Addon.db.profile.GroupRaidNameClassColor end,
                        },
                        BlankGroupRaidCustomFont = { type = "description", order = 309, fontSize = "small",name = "",width = "full", },
                        GroupRaidNameCustomFont = {
                            type = "toggle",
                            order = 310,
                            name = "Use custom font",
                            disabled = function() return not Addon.db.profile.GroupRaidNameShow end,
                        },
                        BlankGroupRaidNameCustomFontName = { type = "description", order = 319, fontSize = "small",name = "",width = "full", },
                        GroupRaidNameFont = {
                            type = "select",
                            order = 320,
                            name = "Font",
                            width = 3/4,
                            dialogControl = "LSM30_Font",
                            values = AceGUIWidgetLSMlists['font'],
                            disabled = function() return not Addon.db.profile.GroupRaidNameShow or not Addon.db.profile.GroupRaidNameCustomFont end,
                        },
                        GroupRaidNameFontSize = {
                            type = "range",
                            order = 330,
                            name = "Size",
                            width = 3/4,
                            min = 2,
                            max = 36,
                            step = 0.5,
                            disabled = function() return not Addon.db.profile.GroupRaidNameShow or not Addon.db.profile.GroupRaidNameCustomFont end,
                        },
                        GroupRaidNameFontFlags = {
                            type = "select",
                            order = 340,
                            name = "Outline",
                            width = 3/4,
                            values = {
                                [""] = "None",
                                ["OUTLINE"] = "Normal",
                                ["THICKOUTLINE"] = "Thick",
                            },
                            disabled = function() return not Addon.db.profile.GroupRaidNameShow or not Addon.db.profile.GroupRaidNameCustomFont end,
                        },
                    },
                },
            },
        },
    },
}

-- The settings every marker source has (markerSourceDefaults, Defaults.lua), as the options of two
-- tabs: Markers (scanning, hide at target, icon and opacity) and Texts.
--   prefix       setting name prefix ("POITrack" = the shared marker settings, "Questie", ...)
--   what         what one marker is called ("marker", "icon", "node", ...)
--   hideKey      name of its "Hide at the tracked target" setting (default <prefix>HideAtTarget)
--   titleHeader  header of the name text's options
local function markerSettingsArgs(prefix, what, hideKey, titleHeader)
    local general = {
        [prefix .. "Radius"] = {
            type = "range",
            order = 20,
            name = "Scanning radius (yards)",
            desc = "Set to 0 for the whole zone. Markers set to show at any distance ignore this limit.",
            min = 0,
            max = 10000,
            softMax = 2000,
            step = 1,
            bigStep = 10,
        },
        ["Header" .. prefix .. "Performance"] = { type = "header", order = 200, name = "Performance" },
        [prefix .. "Interval"] = {
            type = "range",
            order = 210,
            name = "Update throttle",
            desc = "Choose how many compass updates to wait between scans. At the default 60 updates per second, a value of 30 scans twice per second. Change Update frequency on General.",
            min = 1,
            max = 300,
            softMax = 120,
            step = 1,
        },
        [hideKey or (prefix .. "HideAtTarget")] = {
            type = "toggle",
            order = 40,
            name = "Hide " .. what .. " at the tracked target",
            desc = "Hide this marker when the tracked target's pointer is within 10 yards. You can still face the hidden marker and press the tracking key to stop tracking it.",
            width = "full",
        },
        ["Header" .. prefix .. "Node"] = { type = "header", order = 50, name = "Icon" },
        [prefix .. "Offset"] = {
            type = "range", order = 60, name = "Vertical adjustment", desc = VERTICAL_SIDE_DESC,
            min = -64, max = 64, step = 0.5,
        },
        [prefix .. "Scale"] = {
            type = "range", order = 70, name = "Scale",
            min = 0, max = 3, step = 0.01, isPercent = true,
        },
        [prefix .. "RoundIcons"] = {
            type = "toggle", order = 80, name = "Round icons",
            desc = "Show square icons such as items, spells and rewards in a circular frame. Other shapes stay the same.",
            width = "full",
        },
        ["Header" .. prefix .. "Opacity"] = { type = "header", order = 100, name = "Opacity" },
        [prefix .. "OpacityDescription"] = {
            type = "description",
            order = 110,
            name = "Markers fade from Maximum opacity to Minimum opacity as they approach the scanning radius. With a radius of 0, the fade ends at 1,000 yards.",
            fontSize = "medium",
        },
        [prefix .. "OpacityMin"] = {
            type = "range", order = 120, name = "Minimum opacity",
            min = 0, max = 1, step = 0.01, isPercent = true,
        },
        [prefix .. "OpacityMax"] = {
            type = "range", order = 130, name = "Maximum opacity",
            min = 0, max = 1, step = 0.01, isPercent = true,
        },
        [prefix .. "OpacityMinRadius"] = {
            type = "range", order = 140, name = "Fade starts at (yards)",
            desc = "Closer markers use Maximum opacity.",
            min = 0, max = 2000, softMax = 500, step = 1,
        },
    }

    local texts = {
        [prefix .. "TextsDegrees"] = {
            type = "range",
            order = 10,
            name = "Text visibility angle",
            desc = "Show text on the marker you face within this many degrees to either side. Set to 0 to show text on every marker.",
            min = 0,
            max = 360,
            softMax = 30,
            step = 0.5,
        },
        [prefix .. "OpacitySelected"] = {
            type = "range",
            order = 20,
            name = "Faced marker opacity",
            desc = "Sets the opacity of the whole marker when its text appears.",
            min = 0.1,
            max = 1,
            step = 0.01,
            isPercent = true,
            arg = { needs = prefix .. "TextsDegrees" }, -- (for the search)
            disabled = function() return Options[prefix .. "TextsDegrees"] == 0 end,
        },
    }
    markerTextOptions(texts, prefix .. "Title", prefix .. "ShowTitle", titleHeader, 100)
    markerTextOptions(texts, prefix .. "Distance", prefix .. "ShowDistance", "Distance", 200)
    markerTextOptions(texts, prefix .. "Tta", prefix .. "ShowTTA", "Arrival time", 300)
    return general, texts
end

local USE_SHARED_NAME = "Use shared marker settings"
local USE_SHARED_DESC = "Use the radius, update rate, visibility, position, size, opacity and text settings from Marker settings -> Shared icons. Turn this off to customize them here."

-- The shared marker settings in a few lines, for the sections that use them
local function sharedSettingsSummary()
    local lines = {}
    local function add(label, value) lines[#lines + 1] = label .. ": |cffdce3ec" .. value .. "|r" end
    local function percent(value) return ("%d%%"):format(value * 100 + 0.5) end
    local function text(key, show)
        if not Options[show] then return "hidden" end
        if not Options[key .. "CustomFont"] then return "shown" end
        return ("shown, own font (%s, size %s)"):format(Options[key .. "Font"], Options[key .. "FontSize"])
    end
    local radius, degrees = Options.POITrackRadius, Options.POITrackTextsDegrees
    add("Scanning radius", radius == 0 and "the whole zone" or radius .. " yards")
    add("Icon", percent(Options.POITrackScale) .. " size" .. (Options.POITrackRoundIcons and ", round" or "")
        .. (Options.HidePOIAtTarget and ", hidden at the tracked target" or ""))
    add("Opacity", percent(Options.POITrackOpacityMax) .. " near, " .. percent(Options.POITrackOpacityMin) .. " far")
    add("Texts", degrees == 0 and "on every marker" or "on the marker you face")
    add("Name", text("POITrackTitle", "POITrackShowTitle"))
    add("Distance", text("POITrackDistance", "POITrackShowDistance"))
    add("Arrival time", text("POITrackTta", "POITrackShowTTA"))
    return table.concat(lines, "\n")
end

local function editSharedSettings()
    FlatUI.openPath({ "Markers", "Shared" }) -- (OptionsLayout.lua)
end

-- Copies the shared settings to a source's own ones: every setting on its two tabs
local function copySharedSettings(prefix, ...)
    FlatUI.closeColorPicker() -- (its Cancel would put an old color back)
    local defaults = Addon.Defaults.profile
    for _, args in ipairs({ ... }) do
        for key in pairs(args) do
            local name = key:sub(#prefix + 1)
            local shared = name == "HideAtTarget" and "HidePOIAtTarget" or "POITrack" .. name
            if key:sub(1, #prefix) == prefix and defaults[key] ~= nil and defaults[shared] ~= nil then
                local value = Options[shared]
                Options[key] = type(value) == "table" and CopyTable(value) or value
            end
        end
    end
    Addon:UpdateHUDSettings()
end

-- The "Look and texts" tab of a marker source's page: the switch for the shared settings; while it is
-- on, what they are now, and off, the source's own ones on two tabs below it.
--   prefix          the own settings' name prefix
--   switchKey, set  the switch's setting name, and its set function (nil = the page's)
--   markers, texts  the options of the two tabs (markerSettingsArgs)
local function ownMarkerSettingsTab(order, prefix, switchKey, desc, set, markers, texts)
    local function usesShared() return Options[switchKey] end
    return {
        type = "group",
        order = order,
        name = "Look and texts",
        childGroups = "tab",
        arg = { shared = switchKey }, -- (for the search: turned off, it shows the tabs)
        args = {
            [switchKey] = { type = "toggle", order = 1, name = USE_SHARED_NAME, desc = desc, width = "full", set = set },
            SharedNow = {
                type = "group",
                order = 2,
                name = "Shared settings now",
                inline = true,
                hidden = function() return not usesShared() end,
                args = {
                    Summary = { type = "description", order = 1, name = sharedSettingsSummary, fontSize = "medium" },
                    EditShared = {
                        type = "execute",
                        order = 2,
                        name = "Edit shared settings",
                        desc = "Changes under Marker settings -> Shared icons affect every marker that uses shared settings.",
                        arg = { noSearch = true },
                        func = editSharedSettings,
                    },
                },
            },
            CopyShared = {
                type = "execute",
                order = 3,
                name = "Copy the shared settings",
                desc = "Replace the settings on both tabs below with a copy of the current shared settings. Future changes to shared settings won't affect this copy.",
                arg = { noSearch = true },
                hidden = usesShared,
                confirm = true,
                confirmText = "Replace this section's own marker and text settings with the shared ones?",
                func = function() copySharedSettings(prefix, markers, texts) end,
            },
            Settings = { type = "group", order = 10, name = "Icons", hidden = usesShared, args = markers },
            Texts = { type = "group", order = 20, name = "Texts", hidden = usesShared, args = texts },
        },
    }
end

-- Gives a page with tabs (or a tab with tabs) its on/off, above the tabs: while it is off, there are no
-- tabs, only what the page is about (its General tab's explanation). See hideSwitchedOff.
--   key      the toggle's setting
--   pointer  for a pointer type's page: its key in Options.Pointers (switchValue, OptionsSearch.lua)
function addPageSwitch(page, key, desc, pointer)
    page.args[key] = { type = "toggle", order = 5, name = "Enabled", desc = desc, width = "full" }
    -- (beside: the setting next to it in our own window's title line)
    page.arg = { switch = key, pointer = pointer, beside = page.args.copyFrom and "copyFrom" or nil }
    for name, option in pairs(page.args.Settings and page.args.Settings.args or {}) do
        if option.type == "description" and option.order == 0 then
            page.args["Off" .. name] = {
                type = "description",
                order = 0,
                name = option.name,
                fontSize = option.fontSize,
                arg = { whileOff = true },
            }
        end
    end
end

-- Settings of an integration marker module (Markers/Common.lua): the same layout for each, with
-- option names <prefix><setting> mirroring the shared marker settings' POITrack<setting>.
--   prefix  option name prefix ("Questie", "GatherMate")
--   info    { name, order, description, hidden, enabledDesc, what (e.g. "icon"), titleHeader,
--             extraArgs (more options on the General tab), nameRules (see addNameRules) }
function markerModuleOptions(prefix, info)
    local what = info.what
    local markers, texts = markerSettingsArgs(prefix, what, nil, info.titleHeader)
    local general = {
        ModuleDescription = {
            type = "description",
            order = 0,
            name = "|cnACCOUNT_WIDE_FONT_COLOR:" .. info.description .. "|r\n",
            fontSize = "medium",
        },
        -- (the source's own options, 'extraArgs', come here: order 14 to 15)
        HeaderKeybindSpeech = { type = "header", order = 20, name = "Tracking key and speech" },
        [prefix .. "Supertrack"] = {
            type = "toggle",
            order = 21,
            name = "Track with the key",
            desc = prefix == "TomTom" and "Use the tracking key to set or clear the crazy arrow's target."
                or "Let the tracking key select this " .. what .. " when you face it. If it represents a quest in your log, the key tracks the quest directly.",
            width = 1.2,
        },
        ["Speech" .. prefix] = {
            type = "toggle",
            order = 22,
            -- (the source's own name and text for it: registerMarkerSource's 'speech', docs/API.md)
            name = "Use text to speech" .. (info.speechName and " (" .. info.speechName .. ")" or ""),
            desc = info.speechDesc or "Read out the " .. what .. " you face.",
            width = 1.2,
            disabled = function() return not speechOn() end,
        },
    }
    for key, option in pairs(info.extraArgs or {}) do
        general[key] = option
    end
    if info.nameRules then general.NameRules = nameRulesBox("Own line for", 18, info.nameRules) end

    local page = {
        type = "group",
        order = info.order,
        name = info.name,
        childGroups = "tab",
        hidden = info.hidden,
        args = {
            Settings = { type = "group", order = 10, name = "General", args = general },
            Markers = ownMarkerSettingsTab(20, prefix, prefix .."UseMinimapSettings", USE_SHARED_DESC, nil, markers, texts),
        },
    }
    addPageSwitch(page, prefix .. "Enabled", info.enabledDesc)
    return page
end

-- Marker settings -> Shared icons: the settings of every source with "Use shared marker settings" on
-- (the minimap icons by default); they kept the minimap icons' older names (POITrack<name>,
-- HidePOIAtTarget), so no profile had to be converted.
local function sharedMarkerOptionsPage()
    local general, texts = markerSettingsArgs("POITrack", "marker", "HidePOIAtTarget", "Name")
    general.SharedDescription = {
        type = "description",
        order = 0,
        name = "|cnACCOUNT_WIDE_FONT_COLOR:Used by icons with \"" .. USE_SHARED_NAME .. "\" on. Pointers and group members keep their own settings.|r\n",
        fontSize = "medium",
    }
    return {
        type = "group",
        name = "Shared icons",
        childGroups = "tab",
        args = {
            Settings = { type = "group", order = 10, name = "Icons", args = general },
            Texts = { type = "group", order = 20, name = "Texts", args = texts },
        },
    }
end
SharedMarkerOptions = sharedMarkerOptionsPage()

-- The minimap icons' own settings (MinimapIcon<name>) start from the shared ones: turning "Use
-- shared marker settings" off copies each shared value whose own setting was never changed.
local function sameSetting(a, b)
    if type(a) == "table" and type(b) == "table" then
        return a.r == b.r and a.g == b.g and a.b == b.b and a.a == b.a
    end
    return a == b
end

local function copySharedToMinimapIcons()
    local profile, defaults = Addon.db.profile, Addon.Defaults.profile
    local own = poiNodes.settingsPrefix
    for key, default in pairs(defaults) do
        if key:sub(1, #own) == own then
            local name = key:sub(#own + 1)
            local shared = name == "HideAtTarget" and "HidePOIAtTarget" or ("POITrack" .. name)
            if defaults[shared] ~= nil and sameSetting(profile[key], default) then
                local value = profile[shared]
                profile[key] = type(value) == "table" and CopyTable(value) or value
            end
        end
    end
end

-- The Minimap icons page: on/off, shared or own settings, filters and texts
local function minimapIconsOptionsPage()
    local own = "MinimapIcon" -- poiNodes.settingsPrefix (Markers/POI.lua, loaded later)
    local markers, texts = markerSettingsArgs(own, "icon", nil, "Name")
    -- (shown while the icons are off: before they are turned on)
    local descriptions = {
        ModuleDescription = {
            type = "description",
            order = 0,
            arg = { whileOff = true },
            name = "|cnACCOUNT_WIDE_FONT_COLOR:Shows some minimap icons of the current zone with their name, distance and arrival time.|r",
            fontSize = "medium",
        },
        POITrackAlert = {
            type = "description",
            name = WARNING_COLOR .. "Showing many minimap icons can lower your frame rate.|r",
            fontSize = "medium",
            image = "Interface/EncounterJournal/UI-EJ-WarningTextIcon",
            order = 1,
            arg = { whileOff = true },
        },
    }
    local function setUseShared(_, value)
        FlatUI.closeColorPicker() -- (its Cancel would put an old color back)
        Addon.db.profile.POITrackUseMinimapSettings = value
        if not value then copySharedToMinimapIcons() end
        Addon:UpdateHUDSettings()
    end
    local page = {
        type = "group",
        order = 10,
        name = "Minimap icons",
        childGroups = "tab",
        args = {
            ModuleDescription = descriptions.ModuleDescription,
            POITrackAlert = descriptions.POITrackAlert,
            Filter = {
                type = "group",
                order = 20,
                name = "Which icons",
                -- one sub-tab per kind of icon, so each fits without scrolling
                childGroups = "tab",
                args = poiTrackFilterArgs,
            },
            Markers = ownMarkerSettingsTab(30, own, "POITrackUseMinimapSettings",
                USE_SHARED_DESC .. " When you turn this off, only local settings still at their defaults take the shared values.", setUseShared, markers, texts),
        },
    }
    addPageSwitch(page, "POITrackEnabled")
    return page
end
POITrackOptions = minimapIconsOptionsPage()

function Addon:GetPointerTypes()
    local pointerTypes = {}
    for k, v in pairs(Options.Pointers) do
        if not addonPointers[v.value] then pointerTypes[k] = v.name end
    end

    return pointerTypes
end

-- What "Copy ... setting from" copies from another pointer type: the settings every type has, not
-- whether it is on, nor its map/reward texture, nor the ones only Shortest Path or Polestar has.
local COPIED_POINTER_FIELDS = {
    Textures = {
        "stRetexture", "pointerOffset",
        "atlasID", "textureScale", "textureRotate",
        "atlasAltID", "textureAltScale", "textureAltRotate",
    },
    Texts = { "showDistance", "showTTA", "showQuest" },
}
for _, text in ipairs({ "distance", "tta", "quest" }) do
    for _, suffix in ipairs({ "Offset", "CustomFont", "Font", "FontSize", "FontFlags", "FontColor" }) do
        table.insert(COPIED_POINTER_FIELDS.Texts, text .. suffix)
    end
end

-- Targets that are never ready to turn in (setSupertrackTarget always gets completed = false for them):
-- only their progress icon is ever shown.
local NEVER_TURNED_IN = {
    [mapPin] = true, [selectedPin] = true, [corpse] = true, [shortestPath] = true, [polestar] = true,
    [Enum.QuestClassification.WorldQuest] = true, [Enum.QuestClassification.BonusObjective] = true,
}

-- Takes the settings without any effect for that pointer type out of its Icon tab ('args')
local function removeUnusedIconOptions(pointerType, args)
    if NEVER_TURNED_IN[pointerType] then
        for _, key in ipairs({ "headerTurnIn", "atlasAltIDPreview", "atlasAltID", "textureAltScale",
                "textureAltRotate", "atlasAltCustom" }) do
            args[key] = nil
        end
        args.headerCombined.name = "General"
        args.headerProgress.name = "Pointer"
    end
    -- the waypoint diamond only shows the game's own target (updateSuperTrackedTexture)
    if pointerType == tomTom or pointerType == corpse then
        args.stRetexture = nil
    end
    if pointerType == corpse or pointerType == shortestPath then
        args.headerCombined.name = "Position" -- (only the vertical adjustment is left there)
    end
end

-- Asks what to copy (textures, texts or both), then copies it
function Addon:CopyPointerSettings(from, to)
    local source, target = Addon.db.profile.Pointers[from], Addon.db.profile.Pointers[to]
    if not source or not target or source == target then return end
    local question = ("What would you like to copy from \"%s\" to \"%s\"?\n\nThis replaces the selected settings for \"%s\". Icon includes size, rotation, vertical position and waypoint diamond styling. Texts includes which lines appear, their positions and fonts."):format(
        source.name, target.name, target.name)
    local function copy(what)
        for _, field in ipairs(COPIED_POINTER_FIELDS[what]) do
            local value = source[field]
            -- (Polestar's is the on/off of its map pin's look, a tab of its own)
            if field == "stRetexture" and target.value == polestar then value = nil end
            if value ~= nil then
                -- copy tables (colors), so the two pointer types can be edited independently afterwards
                target[field] = type(value) == "table" and CopyTable(value) or value
            end
        end
    end
    local function copier(...)
        local parts = { ... }
        return function()
            FlatUI.closeColorPicker() -- (its Cancel would put an old color back)
            for _, what in ipairs(parts) do copy(what) end
            AceConfigRegistry:NotifyChange(Const.METADATA.NAME)
            Addon:UpdateHUDSettings()
        end
    end
    FlatUI.ask(question, nil, {
        { "Both", copier("Textures", "Texts") }, { "Icon", copier("Textures") }, { "Texts", copier("Texts") },
    })
end

-- A pointer type's textures in a preset: in progress, turn-in
local function presetTextures(presetName, pointerType)
    local presetTable = texturePresets[presetName]
    local preset = presetTable[pointerType]
    local default = texturePresets[defaultTexturePreset][pointerType]
    local reference = preset and preset.reference and presetTable[preset.reference]
    local atlasID = preset and (preset.atlasIDavailable or (reference and reference.atlasIDavailable)) or default.atlasIDavailable
    local atlasAltID = preset and (preset.atlasIDturnin or (reference and reference.atlasIDturnin)) or default.atlasIDturnin or (reference and reference.atlasIDavailable) or default.atlasIDavailable
    return atlasID, atlasAltID
end

-- Sets the pointer textures of every pointer type from a texture preset (texturePresets, Data.lua),
-- as the Presets page's "Set" button and the looks (Looks.lua) do. The caller re-applies the settings.
--   addonsToo  also the pointers of other addons (a look: it styles the whole compass)
function applyTexturePreset(presetName, addonsToo)
    if not texturePresets[presetName] then return end
    for _, v in pairs(Options.Pointers) do
        if questPointers[v.value] and (addonsToo or not addonPointers[v.value]) then
            v.atlasID, v.atlasAltID = presetTextures(presetName, v.value)
            local texture = getPointerTextureByAtlasID(v.atlasID)
            if texture then
                v.textureScale = texture.textureScale or 1
                v.textureRotate = texture.textureRotate and 1 or -1
            end
            texture = getPointerTextureByAtlasID(v.atlasAltID)
            if texture then
                v.textureAltScale = texture.textureScale or 1
                v.textureAltRotate = texture.textureRotate and 1 or -1
            end
        end
    end
end

-- Whether an option is hidden now (its 'hidden' value or function, called with AceConfig's info)
local function optionHidden(option, info)
    local hidden = option.hidden
    if type(hidden) == "function" then return hidden(info) end
    return hidden
end

-- A header, titled box, page or tab with arg = { switch = "<key>" } has an on/off of its own: that toggle,
-- next to the header (or in the box, page or tab). While it is off, everything else there is hidden,
-- except a page's texts above the toggle; those with arg = { whileOff = true } show only while it is
-- off. Our own window draws the toggle in the title's line (OptionsPage.lua).
local function hideSwitchedOff(group)
    local args = group.args
    local function hideWith(key, option, whileOn)
        local switch, hidden = args[key], option.hidden
        option.hidden = function(info)
            -- (a tab's 'hidden' is also asked for the settings in it, AceConfig's inheritance: the
            -- switch is in this group, wherever that is on the way to the setting)
            local path, parent = {}, Addon.Options
            while parent and parent ~= group and #path < #info do
                path[#path + 1] = info[#path + 1]
                parent = parent.args and parent.args[path[#path]]
            end
            path[#path + 1] = key
            -- (a switch that can't be used, e.g. no text to speech in this client: it is off, whatever is saved)
            if isOptionLeftOut(switch, path) then return true end
            local on = readOption("get", switch, path) and true or false
            return on == (whileOn or false) or optionHidden({ hidden = hidden }, info)
        end
    end
    local headers = {}
    for _, option in pairs(args) do
        if option.type == "header" then headers[#headers + 1] = option end
    end
    for _, header in ipairs(headers) do
        local key = type(header.arg) == "table" and header.arg.switch
        if key then
            local nextOrder = math.huge
            for _, other in ipairs(headers) do
                if other.order > header.order and other.order < nextOrder then nextOrder = other.order end
            end
            for otherKey, option in pairs(args) do
                if otherKey ~= key and type(option.order) == "number"
                    and option.order > header.order and option.order < nextOrder then
                    hideWith(key, option)
                end
            end
        end
    end
    if type(group.arg) == "table" and group.arg.switch then
        local key = group.arg.switch
        local onPage = not isInlineGroup(group)
        for otherKey, option in pairs(args) do
            if onPage and option.type == "description" and option.order < args[key].order then
                if type(option.arg) == "table" and option.arg.whileOff then hideWith(key, option, true) end
            elseif otherKey ~= key then
                hideWith(key, option)
            end
        end
    end
end

-- Settings that can't be used right now are hidden, not greyed out (the user's wish: no tabs or
-- controls that can't be clicked). Every option's 'disabled' becomes part of its 'hidden', in the
-- whole tree, so options written with 'disabled' keep working. A spacer (an empty description
-- that breaks a row) hides with the option after it, so no empty lines are left. Run on the
-- finished options and on pages added later (API.lua); a table seen twice is done once.
function hideUnusableOptions(group, seen)
    seen = seen or {}
    local args = group.args
    if seen[group] or type(args) ~= "table" then return end
    seen[group] = true
    for _, option in pairs(args) do
        local disabled = option.disabled
        -- (a method name, AceConfig's handler style, is left as it is: not ours to turn into hidden)
        if disabled ~= nil and type(disabled) ~= "string" then
            option.disabled = nil
            local hidden = option.hidden
            if type(disabled) ~= "function" then
                if disabled then option.hidden = true end
            elseif hidden == nil then
                option.hidden = disabled
            else
                option.hidden = function(info)
                    return optionHidden({ hidden = hidden }, info) or disabled(info)
                end
            end
        end
        if option.type == "group" then
            hideUnusableOptions(option, seen)
        end
    end
    for _, option in pairs(args) do
        if option.type == "description" and option.name == "" and not option.image
            and option.hidden == nil and type(option.order) == "number" then
            local nextOption, nextOrder
            for _, other in pairs(args) do
                local order = other.order
                if type(order) == "number" and order > option.order and (not nextOrder or order < nextOrder) then
                    nextOption, nextOrder = other, order
                end
            end
            if nextOption then
                option.hidden = function(info) return optionHidden(nextOption, info) end
            end
        end
    end
    hideSwitchedOff(group)
end

function Addon:ConstructDefaultsAndOptions()
    local function atlasIDExists(atlasID)
        for _, data in pairs(pointerTextures) do
            if data.atlasID == atlasID then
                return true
            end
        end
        return false
    end
    -- add textures from questPointers into pointerTextures
    for _, preset in pairs(texturePresets) do
        for k, v in pairs(preset) do
            if isTexturePath(v.atlasIDavailable) then -- luacheck: ignore 542
                -- a texture file (Shortest Path's pin): listed by Data.lua, only while its addon is loaded
            elseif ((v.atlasIDavailable and v.atlasIDturnin and v.atlasIDavailable == v.atlasIDturnin) or (v.atlasIDavailable and not v.atlasIDturnin)) and not atlasIDExists(v.atlasIDavailable) then
                local name = v.atlasNameAvailable or (k > 100 and "Recurring") or questPointers[k]
                pointerTextures[name] = { atlasID = v.atlasIDavailable }
                if v.textureScaleAvailable then
                    pointerTextures[name].textureScale = v.textureScaleAvailable
                end
                if v.textureRotateAvailable then
                    pointerTextures[name].textureRotate = v.textureRotateAvailable
                end
            else
                if v.atlasIDavailable and not atlasIDExists(v.atlasIDavailable) then
                    local name = v.atlasNameAvailable or ((k > 100 and "Recurring") or questPointers[k]).." progress"
                    pointerTextures[name] = { atlasID = v.atlasIDavailable }
                    if v.textureScaleAvailable then
                        pointerTextures[name].textureScale = v.textureScaleAvailable
                    end
                    if v.textureRotateAvailable then
                        pointerTextures[name].textureRotate = v.textureRotateAvailable
                    end
                end
                if v.atlasIDturnin and not atlasIDExists(v.atlasIDturnin) then
                    local name = v.atlasNameTurnin or v.atlasNameAvailable or ((k > 100 and "Recurring") or questPointers[k]).." turn-in"

                    pointerTextures[name] = { atlasID = v.atlasIDturnin }
                    if v.textureScaleTurnin then
                        pointerTextures[name].textureScale = v.textureScaleTurnin
                    end
                    if v.textureRotateTurnin then
                        pointerTextures[name].textureRotate = v.textureRotateTurnin
                    end
                end
            end
        end
    end

    local pointersDefaults = {}
    local pointersOptionsArgs = {}

    -- The icon presets' preview: the icons of all pointer types in the chosen preset, on two lines
    local presetTypes = {}
    for k in pairs(questPointers) do
        if not addonPointers[k] then presetTypes[#presetTypes + 1] = k end
    end
    table.sort(presetTypes, function(a, b)
        if (a >= 0) ~= (b >= 0) then return a >= 0 end -- the quest types first
        return math.abs(a) < math.abs(b)
    end)
    -- a preset's icons, each one once (many kinds have the same)
    local function presetIcons(presetName, turnIn)
        local icons, seen = {}, {}
        for _, k in ipairs(presetTypes) do
            local atlasID, atlasAltID = presetTextures(presetName, k)
            if turnIn then atlasID = atlasAltID end
            if not seen[atlasID] then
                seen[atlasID] = true
                icons[#icons + 1] = ("|A:%s:24:24|a"):format(atlasID)
            end
        end
        return table.concat(icons, " ")
    end
    local function presetInUse(presetName)
        for _, k in ipairs(presetTypes) do
            local pointer = Options.Pointers[questPointerIdent .. k]
            local atlasID, atlasAltID = presetTextures(presetName, k)
            if pointer.atlasID ~= atlasID or pointer.atlasAltID ~= atlasAltID then return false end
        end
        return true
    end

    -- presets: a box for each on a tab of their own
    local presetArgs = {
        PresetsDesc = {
            type = "description",
            order = 1,
            name = "A set gives every kind of target its icon at once. This replaces individual icon choices and resets icon scale and rotation.",
            fontSize = "medium",
        },
    }
    SupertrackerOptions.args.Presets = { type = "group", name = "Icon presets", args = presetArgs }
    for presetName in pairs(texturePresets) do
        local inProgress, turnIn = presetIcons(presetName), presetIcons(presetName, true)
        presetArgs[presetName] = {
            type = "group",
            inline = true,
            order = presetName == defaultTexturePreset and 10 or 20, -- (then A to Z)
            name = presetName,
            args = {
                InProgress = {
                    type = "description",
                    order = 10,
                    name = (inProgress == turnIn and "In progress and ready to turn in" or "In progress") .. "\n" .. inProgress,
                },
                TurnIn = {
                    type = "description",
                    order = 20,
                    name = "Ready to turn in\n" .. turnIn,
                    hidden = inProgress == turnIn,
                },
                InUse = {
                    type = "description",
                    order = 25,
                    name = "|cffd9b45bIn use|r", -- (the window's gold)
                    hidden = function() return not presetInUse(presetName) end,
                },
                Use = {
                    type = "execute",
                    order = 30,
                    name = "Use these icons",
                    hidden = function() return presetInUse(presetName) end,
                    desc = "Apply this set to all of the game's targets. This replaces individual icon choices and resets icon scale and rotation.",
                    confirm = true,
                    confirmText = "Use the \"" .. presetName .. "\" icons for all of the game's targets? This replaces their icons and resets icon scale and rotation.",
                    func = function()
                        applyTexturePreset(presetName)
                        Addon:UpdateHUDSettings()
                    end,
                },
            },
        }
    end
    for k, v in pairs(questPointers) do
        -- the options below read and write this pointer type's settings directly, not by their place
        -- in the tree, so they can be shown elsewhere too (the Shortest Path and Polestar pages)
        local pointerKey = questPointerIdent .. k
        local preset = texturePresets[defaultTexturePreset][k]
        local reference = preset and preset.reference and texturePresets[defaultTexturePreset][preset.reference]
        -- defaults
        pointersDefaults[questPointerIdent .. k] = {value = k}
        pointersDefaults[questPointerIdent .. k].name = v
        pointersDefaults[questPointerIdent .. k].atlasID = preset.atlasIDavailable or (reference and reference.atlasIDavailable)
        pointersDefaults[questPointerIdent .. k].atlasAltID = preset.atlasIDturnin or (reference and reference.atlasIDturnin) or (reference and reference.atlasIDavailable) or preset.atlasIDavailable
        pointersDefaults[questPointerIdent .. k].textureScale = preset.textureScaleAvailable or (reference and reference.textureScaleAvailable) or 1
        pointersDefaults[questPointerIdent .. k].textureAltScale = preset.textureScaleTurnin or (reference and reference.textureScaleTurnin) or (reference and reference.textureScaleAvailable) or preset.textureScaleAvailable or 1
        pointersDefaults[questPointerIdent .. k].textureRotate = (preset.textureRotateAvailable and 1) or (reference and reference.textureRotateAvailable and 1) or 0
        pointersDefaults[questPointerIdent .. k].textureAltRotate = (preset.textureRotateTurnin and 1) or (reference and reference.textureRotateTurnin and 1) or (reference and reference.textureRotateAvailable and 1) or (preset.textureRotateAvailable and 1) or 0
        -- the TomTom and Shortest Path pointers above the compass, the others below it (Polestar's
        -- too: it shows the way like the tracked quest, with all its texts)
        pointersDefaults[questPointerIdent .. k].pointerOffset = (k == tomTom or k == shortestPath) and -1.1 or 1
        pointersDefaults[questPointerIdent .. k].enabled = true
        pointersDefaults[questPointerIdent .. k].stRetexture = false
        if k == selectedPin then
            pointersDefaults[questPointerIdent .. k].worldmapTexture = true
            pointersDefaults[questPointerIdent .. k].stRetexture = true
        end
        if k == Enum.QuestClassification.WorldQuest then
            pointersDefaults[questPointerIdent .. k].worldmapTexture = true
            pointersDefaults[questPointerIdent .. k].stRetexture = true
        end
        if k == tomTom then
            pointersDefaults[questPointerIdent .. k].worldmapTexture = false -- "Use TomTom's arrow"
        end
        pointersDefaults[questPointerIdent .. k].showDistance = true
        pointersDefaults[questPointerIdent .. k].showTTA = true
        pointersDefaults[questPointerIdent .. k].showQuest = true
        -- Shortest Path (Markers/ShortestPath.lua): off until turned on, its own pin well above the
        -- compass, a little larger, no texts
        if k == shortestPath then
            pointersDefaults[questPointerIdent .. k].enabled = false
            pointersDefaults[questPointerIdent .. k].pointToCompass = true
            pointersDefaults[questPointerIdent .. k].lookAhead = 40 -- yards (lookAheadBearing)
            pointersDefaults[questPointerIdent .. k].pointerOffset = -1.5
            pointersDefaults[questPointerIdent .. k].textureScale = 1.2
            pointersDefaults[questPointerIdent .. k].textureAltScale = 1.2
            pointersDefaults[questPointerIdent .. k].showDistance = false
            pointersDefaults[questPointerIdent .. k].showTTA = false
            pointersDefaults[questPointerIdent .. k].showQuest = false
        end
        -- Polestar (Markers/Polestar.lua): off until turned on (its own arrow shows the same way)
        if k == polestar then
            pointersDefaults[questPointerIdent .. k].enabled = false
            pointersDefaults[questPointerIdent .. k].legIcons = true -- the leg's icon at a stop (Markers/Polestar.lua)
            -- Polestar's map pin in Polestar's look (polestarPinLook)
            pointersDefaults[questPointerIdent .. k].stRetexture = true
            pointersDefaults[questPointerIdent .. k].stLegIcons = true
            pointersDefaults[questPointerIdent .. k].stStopColor = true
            pointersDefaults[questPointerIdent .. k].stTintWaypoint = true
            pointersDefaults[questPointerIdent .. k].steady = false -- experimental: steadier direction (steadied)
            pointersDefaults[questPointerIdent .. k].lookAhead = 40 -- yards, with steady (walkAngle)
            pointersDefaults[questPointerIdent .. k].floorHint = true -- up or down to the target's floor
            pointersDefaults[questPointerIdent .. k].roamHint = true -- a gathering area's line and glyph
            pointersDefaults[questPointerIdent .. k].escortHint = true -- "Stay with her" while escorting
            pointersDefaults[questPointerIdent .. k].arrowStyle = "polestar" -- Polestar's arrow: as Polestar's own
            pointersDefaults[questPointerIdent .. k].freeRotate = true -- Polestar's arrow points at the target
            pointersDefaults[questPointerIdent .. k].textBacking = "veil" -- behind its texts: Polestar's soft veil
            pointersDefaults[questPointerIdent .. k].textBackingColor = { r = 24/255, g = 29/255, b = 45/255, a = 0.8 } -- #181D2D, Polestar's Dusk background
            pointersDefaults[questPointerIdent .. k].textBackingOverlap = true -- only while a text overlaps another
        end
        pointersDefaults[questPointerIdent .. k].distanceOffset = 0
        pointersDefaults[questPointerIdent .. k].ttaOffset =  0
        pointersDefaults[questPointerIdent .. k].questOffset = 0
        pointersDefaults[questPointerIdent .. k].distanceCustomFont = false
        pointersDefaults[questPointerIdent .. k].distanceFont = "Friz Quadrata TT"
        pointersDefaults[questPointerIdent .. k].distanceFontSize = 12
        pointersDefaults[questPointerIdent .. k].distanceFontColor = {r = 255/255, g = 215/255, b = 0/255, a = 1}
        pointersDefaults[questPointerIdent .. k].distanceFontFlags = ""
        pointersDefaults[questPointerIdent .. k].ttaCustomFont = false
        pointersDefaults[questPointerIdent .. k].ttaFont = "Friz Quadrata TT"
        pointersDefaults[questPointerIdent .. k].ttaFontSize = 12
        pointersDefaults[questPointerIdent .. k].ttaFontColor = {r = 255/255, g = 215/255, b = 0/255, a = 1}
        pointersDefaults[questPointerIdent .. k].ttaFontFlags = ""
        pointersDefaults[questPointerIdent .. k].questCustomFont = false
        pointersDefaults[questPointerIdent .. k].questFont = "Friz Quadrata TT"
        pointersDefaults[questPointerIdent .. k].questFontSize = 12
        pointersDefaults[questPointerIdent .. k].questFontColor = {r = 255/255, g = 215/255, b = 0/255, a = 1}
        pointersDefaults[questPointerIdent .. k].questFontFlags = ""

        -- options
        pointersOptionsArgs[questPointerIdent .. k] = {
            type = "group",
            order = k+10,
            childGroups = "tab",
            name = v,
            get = function(info)
                return Addon.db.profile.Pointers[pointerKey][info[#info]]
            end,
            set = function(info, value)
                Addon.db.profile.Pointers[pointerKey][info[#info]] = value
                Addon:UpdateHUDSettings()
            end,
            args = {}
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Textures = {
            type = "group",
            order = 10,
            name = "Icon",
            args = {}
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Texts = {
            type = "group",
            order = 20,
            name = "Texts",
            args = {}
        }
        pointersOptionsArgs[questPointerIdent .. k].args.copyFrom = {
            type = "select",
            order = 6,
            name = "Copy settings from",
            desc = "Copies the settings of another pointer type. You choose whether to copy its icon, its texts or both.",
            values = function()
                local types = Addon:GetPointerTypes()
                types[pointerKey] = nil
                return types
            end,
            get = function()
                return ""
            end,
            set = function(_, value)
                Addon:CopyPointerSettings(value, pointerKey)
            end
        }
        pointersOptionsArgs[questPointerIdent .. k].args.OffNote = {
            type = "description",
            order = 0,
            name = "While this is off, the compass shows no pointer for this kind of target.",
            fontSize = "medium",
            arg = { whileOff = true },
        }
        addPageSwitch(pointersOptionsArgs[questPointerIdent .. k], "enabled", nil, pointerKey)
        pointersOptionsArgs[questPointerIdent .. k].args.Textures.args.headerCombined = {
            type = "header",
            order = 10,
            name = "Both icons"
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Textures.args.stRetexture = {
            type = "toggle",
            order = 15,
            name = "Use this icon on the waypoint diamond",
            desc = "The game's own mark for the target in the world shows the same icon as the pointer.",
        }
        if k == selectedPin then
            pointersOptionsArgs[questPointerIdent .. k].args.Textures.args.worldmapTexture = {
                type = "toggle",
                order = 20,
                name = "Use the world map's icon",
            }
        end
        if k == Enum.QuestClassification.WorldQuest then
            pointersOptionsArgs[questPointerIdent .. k].args.Textures.args.worldmapTexture = {
                type = "toggle",
                order = 20,
                name = "Use the reward's icon"
            }
        end
        pointersOptionsArgs[questPointerIdent .. k].args.Textures.args.pointerOffset = {
            type = "range",
            order = 30,
            name = "Vertical adjustment",
            desc = VERTICAL_SIDE_DESC,
            min = -5,
            max = 5,
            step = 0.01,
            isPercent = true,
            width = "full",
            -- stored the other way round (negative = above), shown like every other vertical adjustment
            -- (0 - value, as -value would make 0 a "-0")
            get = function(info)
                return 0 - Addon.db.profile.Pointers[pointerKey][info[#info]]
            end,
            set = function(info, value)
                Addon.db.profile.Pointers[pointerKey][info[#info]] = 0 - value
                Addon:UpdateHUDSettings()
            end,
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Textures.args.headerProgress = {
            type = "header",
            order = 100,
            name = "In progress"
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Textures.args.atlasIDPreview = {
            type = "description",
            order = 110,
            name = "",
            width = 1/6,
            image = function()
                local atlasID = Addon.db.profile.Pointers[pointerKey].atlasID
                if atlasID then
                    return getAtlasTexture(atlasID)
                end
                return nil
            end,
            imageWidth = 24,
            imageHeight = 24,
            imageCoords = function()
                local atlasID = Addon.db.profile.Pointers[pointerKey].atlasID
                if atlasID then
                    return getAtlasCoords(atlasID)
                end
            end
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Textures.args.atlasID = {
            type = "select",
            order = 120,
            name = "Icon",
            arg = { icons = true },
            values = function() return getPointerAtlasIDs(Options.Pointers[pointerKey].atlasID, k) end,
            sorting = function() return getSortedPointerAtlasIDKeys(Options.Pointers[pointerKey].atlasID, k) end,
            set = function(info, value)
                Addon.db.profile.Pointers[pointerKey][info[#info]] = value
                local texture = getPointerTextureByAtlasID(value)
                Addon.db.profile.Pointers[pointerKey].textureScale = texture and texture.textureScale or 1
                Addon.db.profile.Pointers[pointerKey].textureRotate = (texture and texture.textureRotate) and 1 or -1
                Addon:UpdateHUDSettings()
            end,
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Textures.args.textureScale = {
            type = "range",
            order = 130,
            name = "Scale",
            min = 0,
            max = 3,
            step = 0.01,
            isPercent = true,
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Textures.args.textureRotate = {
            type = "toggle",
            order = 140,
            name = "Edge rotation",
            desc = "Flip the icon above the compass and rotate it 90° at the edge.",
            width = "full",
            get = function(info)
                return Addon.db.profile.Pointers[pointerKey][info[#info]] and Addon.db.profile.Pointers[pointerKey][info[#info]] > 0
            end,
            set = function(info, value)
                Addon.db.profile.Pointers[pointerKey][info[#info]] = value and 1 or -1
            end,
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Textures.args.atlasCustom = {
            type = "input",
            order = 150,
            name = "Custom icon (atlas ID)",
            desc = "Enter the game's atlas name for the icon you want to use.",
            width = "full",
            get = function()
                return Addon.db.profile.Pointers[pointerKey].atlasID
            end,
            set = function(_, value)
                Addon.db.profile.Pointers[pointerKey].atlasID = value
                Addon:UpdateHUDSettings()
            end,
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Textures.args.headerTurnIn = {
            type = "header",
            order = 200,
            name = "Ready to turn in"
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Textures.args.atlasAltIDPreview = {
            type = "description",
            order = 210,
            name = "",
            width = 1/6,
            image = function()
                local atlasID = Addon.db.profile.Pointers[pointerKey].atlasAltID
                if atlasID then
                    return getAtlasTexture(atlasID)
                end
                return nil
            end,
            imageWidth = 24,
            imageHeight = 24,
            imageCoords = function()
                local atlasID = Addon.db.profile.Pointers[pointerKey].atlasAltID
                if atlasID then
                    return getAtlasCoords(atlasID)
                end
            end
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Textures.args.atlasAltID = {
            type = "select",
            order = 220,
            name = "Icon",
            arg = { icons = true },
            values = function() return getPointerAtlasIDs(Options.Pointers[pointerKey].atlasAltID, k) end,
            sorting = function() return getSortedPointerAtlasIDKeys(Options.Pointers[pointerKey].atlasAltID, k) end,
            set = function(info, value)
                Addon.db.profile.Pointers[pointerKey][info[#info]] = value
                local texture = getPointerTextureByAtlasID(value)
                Addon.db.profile.Pointers[pointerKey].textureAltScale = texture and texture.textureScale or 1
                Addon.db.profile.Pointers[pointerKey].textureAltRotate = (texture and texture.textureRotate) and 1 or -1
                Addon:UpdateHUDSettings()
            end,
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Textures.args.textureAltScale = {
            type = "range",
            order = 230,
            name = "Scale",
            min = 0,
            max = 3,
            step = 0.01,
            isPercent = true,
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Textures.args.textureAltRotate = {
            type = "toggle",
            order = 240,
            name = "Edge rotation",
            desc = "Flip the icon above the compass and rotate it 90° at the edge.",
            width = "full",
            get = function(info)
                return Addon.db.profile.Pointers[pointerKey][info[#info]] and Addon.db.profile.Pointers[pointerKey][info[#info]] > 0
            end,
            set = function(info, value)
                Addon.db.profile.Pointers[pointerKey][info[#info]] = value and 1 or -1
            end,
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Textures.args.atlasAltCustom = {
            type = "input",
            order = 250,
            name = "Custom icon (atlas ID)",
            desc = "Enter the game's atlas name for the icon you want to use.",
            width = "full",
            get = function()
                return Addon.db.profile.Pointers[pointerKey].atlasAltID
            end,
            set = function(_, value)
                Addon.db.profile.Pointers[pointerKey].atlasAltID = value
                Addon:UpdateHUDSettings()
            end,
        }
        removeUnusedIconOptions(k, pointersOptionsArgs[questPointerIdent .. k].args.Textures.args)
        pointersOptionsArgs[questPointerIdent .. k].args.Texts.args.headerDistance = {
            type = "header",
            order = 19,
            name = "Distance",
            arg = { switch = "showDistance" },
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Texts.args.showDistance = {
            type = "toggle",
            order = 20,
            name = "Show",
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Texts.args.distanceOffset = {
            type = "range",
            order = 30,
            name = "Vertical adjustment",
            min = -20,
            max = 20,
            step = 0.5,
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Texts.args.distanceCustomFont = {
            type = "toggle",
            order = 40,
            name = "Use custom font",
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Texts.args.distanceFont = {
            type = "select",
            order = 50,
            name = "Font",
            width = 1,
            dialogControl = "LSM30_Font",
            values = AceGUIWidgetLSMlists['font'],
            disabled = function() return not Options.Pointers[questPointerIdent .. k].distanceCustomFont end,
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Texts.args.distanceFontSize = {
            type = "range",
            order = 60,
            name = "Size",
            width = 3/4,
            min = 2,
            max = 36,
            step = 0.5,
            disabled = function() return not Options.Pointers[questPointerIdent .. k].distanceCustomFont end,
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Texts.args.distanceFontFlags = {
            type = "select",
            order = 70,
            name = "Outline",
            width = 3/4,
            values = {
                [""] = "None",
                ["OUTLINE"] = "Normal",
                ["THICKOUTLINE"] = "Thick",
            },
            disabled = function() return not Options.Pointers[questPointerIdent .. k].distanceCustomFont end,
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Texts.args.distanceFontColor = {
            type = "color",
            order = 80,
            name = "Color",
            width = 1/2,
            hasAlpha = true,
            get = function(info)
                local color = Options.Pointers[pointerKey][info[#info]]
                return color.r, color.g, color.b, color.a
            end,
            set = function (info, r, g, b, a)
                local color = Options.Pointers[pointerKey][info[#info]]
                color.r = r
                color.g = g
                color.b = b
                color.a = a
                Addon:UpdateHUDSettings()
            end,
            disabled = function() return not Options.Pointers[questPointerIdent .. k].distanceCustomFont end,
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Texts.args.headerTTA = {
            type = "header",
            order = 89,
            name = "Arrival time",
            arg = { switch = "showTTA" },
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Texts.args.showTTA = {
            type = "toggle",
            order = 90,
            name = "Show",
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Texts.args.ttaOffset = {
            type = "range",
            order = 100,
            name = "Vertical adjustment",
            min = -20,
            max = 20,
            step = 0.5,
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Texts.args.ttaCustomFont = {
            type = "toggle",
            order = 110,
            name = "Use custom font",
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Texts.args.ttaFont = {
            type = "select",
            order = 120,
            name = "Font",
            width = 1,
            dialogControl = "LSM30_Font",
            values = AceGUIWidgetLSMlists['font'],
            disabled = function() return not Options.Pointers[questPointerIdent .. k].ttaCustomFont end,
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Texts.args.ttaFontSize = {
            type = "range",
            order = 130,
            name = "Size",
            width = 3/4,
            min = 2,
            max = 36,
            step = 0.5,
            disabled = function() return not Options.Pointers[questPointerIdent .. k].ttaCustomFont end,
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Texts.args.ttaFontFlags = {
            type = "select",
            order = 140,
            name = "Outline",
            width = 3/4,
            values = {
                [""] = "None",
                ["OUTLINE"] = "Normal",
                ["THICKOUTLINE"] = "Thick",
            },
            disabled = function() return not Options.Pointers[questPointerIdent .. k].ttaCustomFont end,
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Texts.args.ttaFontColor = {
            type = "color",
            order = 150,
            name = "Color",
            width = 1/2,
            hasAlpha = true,
            get = function(info)
                local color = Options.Pointers[pointerKey][info[#info]]
                return color.r, color.g, color.b, color.a
            end,
            set = function (info, r, g, b, a)
                local color = Options.Pointers[pointerKey][info[#info]]
                color.r = r
                color.g = g
                color.b = b
                color.a = a
                Addon:UpdateHUDSettings()
            end,
            disabled = function() return not Options.Pointers[questPointerIdent .. k].ttaCustomFont end,
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Texts.args.headerQuest = {
            type = "header",
            order = 159,
            name = "Name",
            arg = { switch = "showQuest" },
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Texts.args.showQuest = {
            type = "toggle",
            order = 160,
            name = "Show",
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Texts.args.questOffset = {
            type = "range",
            order = 170,
            name = "Vertical adjustment",
            min = -20,
            max = 20,
            step = 0.5,
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Texts.args.questCustomFont = {
            type = "toggle",
            order = 180,
            name = "Use custom font",
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Texts.args.questFont = {
            type = "select",
            order = 190,
            name = "Font",
            width = 1,
            dialogControl = "LSM30_Font",
            values = AceGUIWidgetLSMlists['font'],
            disabled = function() return not Options.Pointers[questPointerIdent .. k].questCustomFont end,
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Texts.args.questFontSize = {
            type = "range",
            order = 200,
            name = "Size",
            width = 3/4,
            min = 2,
            max = 36,
            step = 0.5,
            disabled = function() return not Options.Pointers[questPointerIdent .. k].questCustomFont end,
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Texts.args.questFontFlags = {
            type = "select",
            order = 210,
            name = "Outline",
            width = 3/4,
            values = {
                [""] = "None",
                ["OUTLINE"] = "Normal",
                ["THICKOUTLINE"] = "Thick",
            },
            disabled = function() return not Options.Pointers[questPointerIdent .. k].questCustomFont end,
        }
        pointersOptionsArgs[questPointerIdent .. k].args.Texts.args.questFontColor = {
            type = "color",
            order = 220,
            name = "Color",
            width = 1/2,
            hasAlpha = true,
            get = function(info)
                local color = Options.Pointers[pointerKey][info[#info]]
                return color.r, color.g, color.b, color.a
            end,
            set = function (info, r, g, b, a)
                local color = Options.Pointers[pointerKey][info[#info]]
                color.r = r
                color.g = g
                color.b = b
                color.a = a
                Addon:UpdateHUDSettings()
            end,
            disabled = function() return not Options.Pointers[questPointerIdent .. k].questCustomFont end,
        }
        -- the order everywhere: name (159 to 220), distance, arrival time
        for key, option in pairs(pointersOptionsArgs[questPointerIdent .. k].args.Texts.args) do
            local name = key:lower()
            if name:find("distance", 1, true) or name:find("tta", 1, true) then option.order = option.order + 300 end
        end
    end

    self.Defaults.profile.Pointers = pointersDefaults
    self.db = LibStub("AceDB-3.0"):New(ADDON_NAME .. "DB", self.Defaults, true)
    SupertrackerOptions.args.Pointers.args = pointersOptionsArgs
    -- The TomTom pointer's settings live on the TomTom page (Crazy arrow tab), next to the
    -- waypoints.
    local arrowKey = questPointerIdent .. tomTom
    local arrowOptions = pointersOptionsArgs[arrowKey]
    pointersOptionsArgs[arrowKey] = nil
    -- the TomTom waypoints' page, built by their registration (Markers/TomTom.lua, API.lua)
    local tomTomPage
    for _, source in ipairs(markerModules) do
        if source.prefix == "TomTom" then tomTomPage = source.optionsPage end
    end
    arrowOptions.name, arrowOptions.order = "Crazy arrow", 20
    arrowOptions.args.Textures.order, arrowOptions.args.Texts.order = 20, 30
    arrowOptions.args.Settings = {
        type = "group",
        order = 10,
        name = "General",
        args = {
            ArrowDescription = {
                type = "description",
                order = 0,
                name = "Show a pointer to TomTom's crazy arrow waypoint.\n",
                fontSize = "medium",
            },
            HideTomTomAtTarget = {
                type = "toggle",
                order = 1,
                name = "Hide duplicate TomTom pointer",
                desc = "Hide the TomTom pointer when its waypoint is within 10 yards of the tracked target and that target's pointer is enabled.",
                width = "full",
                get = function() return Options.HideTomTomAtTarget end,
                set = function(_, value)
                    Options.HideTomTomAtTarget = value
                    Addon:UpdateHUDSettings()
                end,
            },
            TomTomRoute = {
                type = "toggle",
                order = 1.5,
                name = "Lead the way with a route",
                desc = "Follow the route to the waypoint one stop at a time. Choose the planner under Tracked target -> Route & arrival -> Route provider.",
                width = "full",
                disabled = function() return not routeProviders() end,
                get = function() return Options.TomTomRoute end,
                set = function(_, value)
                    Options.TomTomRoute = value
                    resetRoute("tomtom")
                    reapplyTomTomTarget()
                end,
            },
            SpeechTomTomArrow = {
                type = "toggle",
                order = 2,
                name = "Use text to speech",
                desc = "Read out the crazy arrow's waypoint when you face it.",
                width = "full",
                disabled = function() return not speechOn() end,
                get = function() return Options.SpeechTomTomArrow end,
                set = function(_, value) Options.SpeechTomTomArrow = value end,
            },
        },
    }
    -- the pointer type's worldmapTexture: the texture given with the target (setSupertrackTarget)
    arrowOptions.args.Textures.args.worldmapTexture = {
        type = "toggle",
        order = 5,
        name = "Use TomTom's arrow",
        desc = "Use the arrow from TomTom's minimap theme for both active waypoints and turn-ins. It points toward the compass and turns sideways at the edge.",
        width = "full",
    }
    -- with it the chosen icons and their rotation do nothing (applyPointerTexture), only the scales count
    for _, key in ipairs({ "atlasIDPreview", "atlasID", "textureRotate", "atlasCustom",
            "atlasAltIDPreview", "atlasAltID", "textureAltRotate", "atlasAltCustom" }) do
        arrowOptions.args.Textures.args[key].disabled = function()
            return Options.Pointers[arrowKey].worldmapTexture
        end
    end
    arrowOptions.args.OffNote = nil -- (its General tab's explanation instead)
    addPageSwitch(arrowOptions, "enabled", nil, arrowKey)
    -- the waypoints and the arrow are turned on and off each on its own: two tabs
    TrackingOption.args.TomTom = {
        type = "group",
        order = tomTomPage.order,
        name = "TomTom",
        childGroups = "tab",
        hidden = tomTomPage.hidden,
        args = { Waypoints = tomTomPage, Pointers = arrowOptions },
    }
    speechSourceArgs.SpeechTomTom.name = "TomTom waypoints"
    addAddonSpeech("SpeechTomTomArrow", "TomTom crazy arrow", "The crazy arrow's waypoint.", tomTomPage.hidden)
    tomTomPage.name, tomTomPage.order = "Waypoints", 10
    -- (TomTom's waypoint dots are never the square icons "Round icons" is for)
    tomTomPage.args.Markers.args.Settings.args.TomTomRoundIcons = nil
    -- the Shortest Path pointer's settings: on its own page under Tracking, like TomTom's
    local spfKey = questPointerIdent .. shortestPath
    local spfOptions = pointersOptionsArgs[spfKey]
    pointersOptionsArgs[spfKey] = nil
    TrackingOption.args.ShortestPath = shortestPathOptionsPage(spfKey, spfOptions)
    -- the Polestar pointer's settings: on its own page under Tracking too
    local polestarKey = questPointerIdent .. polestar
    local polestarOptions = pointersOptionsArgs[polestarKey]
    pointersOptionsArgs[polestarKey] = nil
    -- with the pages of Polestar's leg end, destination and minimap icons (Markers/PolestarIcons.lua) as tabs
    local onPolestarPage = { PolestarLegEnd = true, PolestarDestination = true, PolestarIcons = true }
    local polestarPages = {}
    for _, source in ipairs(markerModules) do
        if onPolestarPage[source.prefix] then polestarPages[source.prefix] = source.optionsPage end
    end
    TrackingOption.args.Polestar = polestarOptionsPage(polestarKey, polestarOptions,
        polestarPages.PolestarLegEnd, polestarPages.PolestarDestination, polestarPages.PolestarIcons)
    addAddonSpeech("SpeechPolestar", "Polestar arrow", "Where the Polestar pointer leads.", TrackingOption.args.Polestar.hidden)
    TrackingOption.args.WaypointUI = WaypointUIOptions -- (Markers/WaypointUI.lua)
    -- sources registered through the public interface (API.lua) bring their own page
    for _, source in ipairs(markerModules) do
        if source.prefix == "Questie" then
            -- its icons, and a setting for the glow (Glow.lua) that works without them: two tabs
            local icons = source.optionsPage
            -- (its settings are one level deeper then)
            for _, rule in ipairs(source.nameRuleList or {}) do
                if rule.needsPath then table.insert(rule.needsPath, 3, "Icons") end
            end
            TrackingOption.args.Questie = {
                type = "group",
                order = icons.order,
                name = "Questie",
                childGroups = "tab",
                hidden = icons.hidden,
                args = {
                    Icons = icons,
                    QuestAreas = {
                        type = "group",
                        order = 20,
                        name = "Quest areas",
                        hidden = function() return not glowAvailable() end,
                        args = {
                            QuestAreasNote = {
                                type = "description",
                                order = 1,
                                name = "Turn on the glow under Quest areas & glow to use this setting.",
                                fontSize = "medium",
                                hidden = function() return Options.GlowEnabled end,
                            },
                            GlowQuestieAreas = {
                                type = "toggle",
                                order = 10,
                                name = "Keep the game's quest areas on for the glow",
                                desc = "Questie's \"Questie\" and \"pfQuest\" themes hide the game's quest areas. Keep them visible so the compass can glow.\n\nYou'll also see the game's quest markers alongside Questie's on the map and minimap. CompassHUD reapplies this setting at login and when you change themes. Turning it or the glow off restores Questie's theme setting.",
                                width = "full",
                                arg = { needs = { "QuestAreas", "GlowBox", "GlowEnabled" } }, -- (for the search)
                                disabled = function() return not Options.GlowEnabled end,
                            },
                        },
                    },
                },
            }
            icons.name, icons.order = "Minimap icons", 10
        elseif source.optionsPage and not onPolestarPage[source.prefix] and source.optionsPage ~= tomTomPage then
            TrackingOption.args[source.prefix] = source.optionsPage
        end
    end
    -- the settings on their pages (OptionsLayout.lua)
    buildOptionsLayout(TrackingOption)
    -- (before the profiles page: AceDBOptions gives every addon the same args table, whose
    -- disabled = "HasNoProfiles" would turn into always hidden, for all of them)
    hideUnusableOptions(self.Options)
    addProfilesPage(AceDBOptions:GetOptionsTable(self.db))

    -- (registered for its change messages, NotifyChange; our own window draws them, OptionsWindow.lua)
    AceConfig:RegisterOptionsTable(Const.METADATA.NAME, self.Options)
    self:AddToGameSettings()
end
