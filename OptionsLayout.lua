-- Where every setting is: the pages, tabs and boxes of the options, as one table ('layout'). The settings
-- themselves (names, get/set, when they are hidden) are defined in Options.lua, Looks.lua and the files
-- under Markers/, each in a group of its own; here they are taken out of those groups by name and put
-- where a player looks for them. To move a setting, move its line. How to add one, and the rules for
-- names, on/offs, experimental options, ...: docs/OPTIONS.md.
--
-- The rule on every level (pages, tabs, boxes, settings): what is more general or changes more things
-- stands above the specific. Everything about another addon is on that addon's page.
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local pairs, ipairs, type, unpack, error = pairs, ipairs, type, unpack, error
local table = table

-- A button that opens another page
local function linkTo(name, desc, ...)
    local path = { ... }
    return {
        type = "execute",
        name = name,
        desc = desc,
        arg = { noSearch = true },
        func = function() FlatUI.openPath(path) end,
    }
end

------------------------------------------------------------------------------------------------
-- Settings that exist only because of the layout
------------------------------------------------------------------------------------------------

local POINTERS_PATH = { "TrackedTarget", "Pointers" }

local function chosenPointerType()
    return selectedOptionTab(POINTERS_PATH)
end

-- Shows another pointer type, on the same tab (Icon, Texts)
local function choosePointerType(key)
    local tab = selectedOptionTab({ POINTERS_PATH[1], POINTERS_PATH[2], chosenPointerType() })
    selectOptionTabs({ POINTERS_PATH[1], POINTERS_PATH[2], key, tab })
end

-- The pointer type of what the game tracks now, if it can be chosen here
local function trackedPointerType()
    local key = gameTargetPointerType
    return key and Addon:GetPointerTypes()[key] and key or nil
end

-- Which of the pointer types is shown below
local pointerChooser = {
    type = "group",
    inline = true,
    name = "", -- (its one setting says it)
    args = {
        Kind = {
            type = "select",
            order = 10,
            name = "Kind of target",
            desc = "The settings below are for this kind only.",
            arg = { noSearch = true },
            values = function()
                local types = Addon:GetPointerTypes()
                for key, name in pairs(types) do
                    if not Options.Pointers[key].enabled then types[key] = name .. " (off)" end
                end
                return types
            end,
            sorting = function()
                local keys = {}
                for _, key in ipairs((sortedOptionKeys(SupertrackerOptions.args.Pointers.args, { unpack(POINTERS_PATH) }))) do
                    if Options.Pointers[key] then keys[#keys + 1] = key end
                end
                return keys
            end,
            get = chosenPointerType,
            set = function(_, key) choosePointerType(key) end,
        },
        EditCurrent = {
            type = "execute",
            order = 20,
            name = function()
                local key = trackedPointerType()
                return "Edit current target" .. (key and ": " .. Options.Pointers[key].name or "")
            end,
            desc = "Shows the settings for the kind of target you are tracking now.",
            arg = { noSearch = true },
            hidden = function()
                local key = trackedPointerType()
                return not key or key == chosenPointerType()
            end,
            func = function() choosePointerType(trackedPointerType()) end,
        },
        ToPresets = linkTo("Icon presets for all kinds", "Ready-made sets of icons for all kinds of targets at once.", "TrackedTarget", "Presets"),
    },
}

-- Whether the tracking key has icons to work on: the minimap icons, or an addon's with "Track with the key"
local function trackingKeyHasIcons()
    if Options.POITrackEnabled then return true end
    for _, source in ipairs(markerModules) do
        local page = source.optionsPage
        if page and Options[source.prefix .. "Enabled"] and Options[source.prefix .. "Supertrack"]
            and not (type(page.hidden) == "function" and page.hidden()) then
            return true
        end
    end
    return false
end

------------------------------------------------------------------------------------------------
-- The layout
--
-- A page: { key, name, tabs = { tab, ... } } or { key, name, <contents> }; { title } = a heading in the
-- sidebar; { addons = true } = the pages of the loaded addons, A to Z.
-- The contents of a page or tab, in the order they are shown:
--   "Name"                     the setting (or group) of that name in the group 'from'
--   "Group/Name"               one in another group (see 'groups' below)
--   { header, switch }         starts a box; switch = the on/off of it in its title line
--   { box, switch, hidden, wide, <contents> }   a box that can hold headers of its own; wide = always
--                              the page's whole width
--   { key = , option = }       one that is defined here
--   { feature = name, detail, path, switch, caption }   a line that opens another page, with that page's
--                              on/off ('switch', anywhere on the page; 'caption' = a word before it)
-- firstTab = the tab a page opens on, when that isn't its first one.
-- A page or tab with an on/off of its own: switch = its name. One that is taken as it is: whole = the
-- group, with 'first' and 'last' = contents added before and after it.
------------------------------------------------------------------------------------------------

local function nameBox(member) -- the names of party or raid members
    return {
        box = "Name", key = "NameBox", switch = member .. "NameShow",
        member == "GroupParty" and "Settings/GroupPartyFullName" or "Settings/GroupRaidFullName",
        member .. "NameOffset",
        { header = "Font" },
        member .. "NameCustomFont", member .. "NameFont", member .. "NameFontSize", member .. "NameFontFlags",
        member .. "NameClassColor", member .. "NameFontColor",
        { header = "Background and border" },
        member .. "NameBackground", member .. "NameBackgroundClass", member .. "NameBackgroundColor",
        member .. "NameBorder", member .. "NameBorderThickness", member .. "NameBorderClass", member .. "NameBorderColor",
        member .. "NameCornerRadius",
    }
end

local function trackingKeyText()
    local key = GetBindingKey("COMPASSHUD_SUPERTRACK")
    return (key and GetBindingText(key) or "not bound") .. ": track the marker you face"
end

local layout = {
    { key = "Overview", name = "Overview", from = "Settings", switch = "Enabled",
        { key = "OffNote", option = {
            type = "description",
            name = "|cnACCOUNT_WIDE_FONT_COLOR:CompassHUD is off. Your settings are kept.|r",
            fontSize = "medium",
            arg = { whileOff = true },
        } },
        "Enabled",
        { feature = "Looks", detail = "try a ready-made look", path = { "Looks" } },
        { feature = "Move and resize", detail = "size, position and when the compass appears", path = { "Size" }, switch = "Lock", caption = "Locked" },
        { feature = "Speech", detail = "hear the name of the marker you face", path = { "Speech" }, switch = "SpeechEnabled" },
        { header = "On the compass" },
        { feature = "Tracked target", detail = "your quest, map pin or waypoint", path = { "TrackedTarget", "Pointers" } },
        { feature = "Quest area glow", detail = "the compass glows inside a quest's area", path = { "QuestAreas" }, switch = "GlowEnabled" },
        { feature = "Minimap icons", detail = "flight masters, rares, dungeons, ...", path = { "MinimapIcons" }, switch = "POITrackEnabled" },
        { feature = "Party", detail = "where your party members are", path = { "Group", "Party" }, switch = "GroupShowParty" },
        { feature = "Raid", detail = "where your raid members are", path = { "Group", "Raid" }, switch = "GroupShowRaid" },
        { feature = "Heading", detail = "your direction in degrees", path = { "Appearance", "Heading" }, switch = "HeadingEnabled" },
        { feature = "Tracking key", detail = trackingKeyText, path = { "TrackingKey" } },
    },

    { title = "Compass" },
    { key = "Looks", name = "Looks", whole = "Looks" },
    { key = "Appearance", name = "Appearance", tabs = {
        { key = "Frame", name = "Frame", from = "Display",
            { header = "Background" },
            "Transparency", "Background", "BackgroundColor",
            { header = "Border" },
            "Border", "BorderThickness", "BorderColor", "CornerRadius",
            "LineGroup", "ShadowGroup",
            { header = "Related" },
            { key = "ToMarkerText", option = linkTo("Marker texts", "Units and the default marker font.", "Markers", "Text") },
            { key = "ToMarkerSize", option = linkTo("Marker size", "How big the markers are, and what happens to them at the compass's edge.", "Markers", "Size") },
        },
        { key = "Directions", name = "Directions",
            "Settings/Degrees", "CompassHUD/CustomCompass", "Display/FacingGroup",
        },
        { key = "Heading", name = "Heading", from = "Heading", switch = "HeadingEnabled",
            "HeadingTrueNorth", "HeadingDecimals",
            { header = "Position and size" },
            "HeadingScale", "HeadingWidth", "HeadingPosition", "HeadingTransparency", "HeadingStrataLevel",
            { header = "Text" },
            "HeadingFontPositionV", "HeadingFontPositionH", "HeadingFont", "HeadingFontSize", "HeadingFontFlags", "HeadingFontColor",
            { header = "Background and border" },
            "HeadingBackground", "HeadingBackgroundColor",
            "HeadingBorder", "HeadingBorderThickness", "HeadingBorderColor", "HeadingCornerRadius",
        },
        { key = "Fade", name = "Fade", whole = "Display/EdgeFadeGroup" },
    } },
    { key = "Size", name = "Size & visibility", from = "Settings",
        { header = "Size" },
        "Scale", "SizeMode", "HorizontalScale", "Width", "VerticalScale", "Height", "ResetSize",
        { header = "Position" },
        "Lock", "Center", "Reset",
        { header = "When it shows" },
        "Visibility", "HideAtNPC",
        { header = "Layer" },
        "Strata", "Level",
        { header = "Related" },
        { key = "ToMarkerSize", option = linkTo("Marker size", "Width and Height leave marker size unchanged. Scale resizes the whole compass, including markers.", "Markers", "Size") },
        { key = "ToFieldOfView", option = linkTo("Field of view", "Choose how much of your surroundings the compass shows, in degrees.", "Appearance", "Directions") },
    },

    { title = "Markers" },
    { key = "Markers", name = "Marker settings", tabs = {
        { key = "Text", name = "Text", from = "Settings",
            { header = "Distance and arrival time" },
            "UseMeters", "RoundDistance", "StraightArrivalTime",
            { header = "Default marker font", switch = "PointerFontCustom" },
            "Font/PointerFontCustom", "Font/PointerFontDesc",
            "Font/PointerFont", "Font/PointerFontSize", "Font/PointerFontFlags", "Font/PointerFontColor",
        },
        -- (a box for each topic: in one, the page would put the signs under the list that hides them)
        { key = "LongNames", name = "Long names", from = "Font",
            { box = "How names are shown", key = "Lines", wide = true,
                "PointerLongNames", "PointerLongNamesAbove", "PointerTitleMaxWidth",
            },
            -- (the addons' rules can come late: addNameRules, Options.lua)
            { key = "NameRules", option = {
                type = "group", inline = true, name = "What gets its own line", args = nameRuleArgs,
                arg = { wide = true }, hidden = onlyOneLineNames,
            } },
            { box = "Your own rules", key = "Signs", wide = true, hidden = onlyOneLineNames,
                { key = "NameSignsDesc", option = {
                    type = "description", fontSize = "medium",
                    name = "Names from any source also start a new line at the signs you enter here. Put a space between signs.",
                } },
                "PointerNameSigns",
            },
        },
        { key = "Size", name = "Size & edges",
            "Settings/IconScale",
            { header = "At the compass's edge" },
            "Target/PointerStay", "GroupSettings/GroupStay", "Target/StayArrow",
        },
        { key = "Shared", name = "Shared icons", whole = "Shared" },
    } },
    -- (the presets come first as they change all kinds, but the page opens on the single ones)
    { key = "TrackedTarget", name = "Tracked target", firstTab = "Pointers", tabs = {
        { key = "Presets", name = "Icon presets", whole = "Presets" },
        { key = "Pointers", name = "Pointers", whole = "Pointers" },
        { key = "Route", name = "Route & arrival", from = "Target",
            { header = "Navigation" },
            "OtherZonePointer", "RouteProvider", "HideFar",
            { header = "When you're there", switch = "HereShow" },
            "HereShow", "HereYards", "HereEffect", "HereEffectColor", "HereText",
            { header = "Related" },
            { key = "ToQuestAreas", option = linkTo("Quest areas & glow", "What shows while you are inside a quest's area.", "QuestAreas") },
        },
    } },
    { key = "QuestAreas", name = "Quest areas & glow", from = "Glow",
        "GlowUnavailable",
        { box = "Glow inside quest areas", key = "GlowBox", switch = "GlowEnabled", wide = true, hidden = function() return not glowAvailable() end,
            "GlowDesc", "GlowEaseAfter", "GlowEaseTo",
        },
        "GlowSuper", "GlowOther", -- (side by side)
        { header = "Texts inside a quest area" },
        "Target/HereAreaText", "Target/AreaDistanceGlyph", "Target/AreaDistanceGlyphCustom",
        { header = "Related" },
        { key = "ToRoute", option = linkTo("Route & arrival", "Turn on \"Show when you're there\" under Route & arrival to show the quest area message instead of Arrival time.", "TrackedTarget", "Route") },
    },
    { key = "MinimapIcons", name = "Minimap icons", whole = "MinimapIcons" },
    { key = "Group", name = "Party & raid", tabs = {
        { key = "Icons", name = "Member icons", whole = "GroupIcons",
            first = { "GroupSettings/ModuleDescription", "GroupSettings/GroupAlert" },
            last = { { header = "Performance" }, "GroupSettings/GroupInterval" },
        },
        { key = "Party", name = "Party", from = "Party", switch = "Settings/GroupShowParty", nameBox("GroupParty") },
        { key = "Raid", name = "Raid", from = "Raid", switch = "Settings/GroupShowRaid", nameBox("GroupRaid") },
    } },

    { title = "Controls" },
    { key = "Speech", name = "Speech", from = "Speech", switch = "SpeechEnabled",
        "SpeechDesc", "SpeechUnavailable", "SpeechEnabled",
        { header = "Voice" },
        "SpeechVoice", "SpeechTest", "SpeechRate", "SpeechVolume", "SpeechChannelNote",
        "SpeechSources",
        { header = "Timing and details" },
        "SpeechDistance", "SpeechOnlyShownNames", "SpeechDegrees", "SpeechDelay",
    },
    { key = "TrackingKey", name = "Tracking key", from = "Key",
        "POITrackKeyBinding",
        { key = "NoIcons", option = {
            type = "description",
            name = "|cnNORMAL_FONT_COLOR:The key has nothing to track yet. Turn on Minimap icons to get started.|r",
            fontSize = "medium",
            hidden = trackingKeyHasIcons,
        } },
        { key = "ToMinimapIcons", option = linkTo("Open Minimap icons", nil, "MinimapIcons") },
        "POITrackWaypointNote", "SupertrackDegrees", "SupertrackSourcesDesc",
        { header = "Pins placed with this key" },
        "POITrackTextureNote", "POITrackWorldmapTexture", "POITrackSTRetexture", "POITrackWaypointRoundIcons",
    },

    { title = "Addons" },
    { addons = true },

    { title = "More" },
    { key = "General", name = "General", from = "Settings",
        "Minimap", "Compartment",
        { header = "Performance" },
        "Interval",
        { header = "For troubleshooting" },
        "Debug",
    },
    { key = "Profiles", name = "Profiles", profiles = true },
}

------------------------------------------------------------------------------------------------
-- Putting the settings there
------------------------------------------------------------------------------------------------

local groups -- [name] = the group the settings are defined in, while buildOptionsLayout runs

-- Takes a setting or group out of the group it is defined in; returns its key and itself
local function take(path, from)
    local groupName, key = path:match("^(.-)/(.+)$")
    groupName, key = groupName or from, key or path
    local args = groups[groupName].args
    local option = args[key]
    if not option then error("Options layout: there is no " .. groupName .. "/" .. key) end
    args[key] = nil
    return key, option
end

local ORDER_STEP = 10
ADDON_PAGE_ORDER = 100 -- the same for every addon's page (also one that comes late, API.lua)

-- Fills args with the contents, in their order, the first one after 'order'
local function place(args, contents, from, order)
    local headers = 0
    local function add(key, option)
        order = order + ORDER_STEP
        option.order = order
        args[key] = option
    end
    -- the on/off comes first, unless the contents say where (texts before it stay while it is off)
    local listed = false
    for _, item in ipairs(contents) do listed = listed or item == contents.switch end
    if contents.switch and not listed then add(take(contents.switch, from)) end
    for _, item in ipairs(contents) do
        if type(item) == "string" then
            add(take(item, from))
        elseif item.header then
            headers = headers + 1
            add("Header" .. order .. "_" .. headers, {
                type = "header", name = item.header, arg = item.switch and { switch = item.switch } or nil,
            })
        elseif item.box then
            local box = {
                type = "group", inline = true, name = item.box, hidden = item.hidden,
                arg = { switch = item.switch and item.switch:match("([^/]+)$"), wide = item.wide },
                args = {},
            }
            place(box.args, item, item.from or from, 0)
            add(item.key, box)
        elseif item.feature then
            -- (the key is the switch's: its get and set read it from there)
            local option = linkTo(item.feature, type(item.detail) == "string" and item.detail or nil, unpack(item.path))
            option.arg.opens, option.arg.detail, option.arg.caption = item.path, item.detail, item.caption
            option.width = "full"
            if item.switch then option.type, option.func = "toggle", nil end
            add(item.switch or "To" .. item.path[1], option)
        else
            add(item.key, item.option)
        end
    end
    return order
end

local function profileGet(info)
    return Addon.db.profile[info[#info]]
end

local function profileSet(info, value)
    Addon.db.profile[info[#info]] = value
    Addon:UpdateHUDSettings()
end

-- The group of a page or tab
local function makeGroup(spec, order)
    local group
    if spec.whole then
        group = groups[spec.whole]
        if group then
            groups[spec.whole] = nil
        else
            local _
            _, group = take(spec.whole)
        end
        group.inline, group.name = nil, spec.name
        if spec.first then
            -- (the group's own ones start at 100 there: these go before them)
            place(group.args, spec.first, nil, 0)
        end
        if spec.last then place(group.args, spec.last, nil, 1000) end
    else
        group = { type = "group", name = spec.name, args = {} }
        if spec.switch then group.arg = { switch = spec.switch:match("([^/]+)$") } end
        if spec.tabs then
            group.childGroups = "tab"
            if spec.firstTab then group.arg = { firstTab = spec.firstTab } end
            for i, tab in ipairs(spec.tabs) do group.args[tab.key] = makeGroup(tab, i * ORDER_STEP) end
        else
            place(group.args, spec, spec.from, 0)
        end
    end
    group.order = order
    return group
end

-- The setting of that name anywhere in the group
local function findOption(group, name)
    if group.args[name] then return group.args[name] end
    for _, option in pairs(group.args) do
        local found = option.type == "group" and findOption(option, name)
        if found then return found end
    end
end

-- The on/offs of the 'feature' lines do what the ones on their pages do
local function connectFeatures(pages)
    for _, spec in ipairs(layout) do
        for _, item in ipairs(spec) do
            if item.feature and item.switch then
                local option = pages[spec.key].args[item.switch]
                local original = findOption(pages[item.path[1]], item.switch)
                option.get, option.set, option.disabled = original.get, original.set, original.disabled
                option.desc = original.desc
            end
        end
    end
end

-- Reports the settings the layout doesn't mention: they would be missing from the options
local function reportForgotten(name, args)
    for key, option in pairs(args) do
        if option.type ~= "description" and option.type ~= "header" then
            if option.type ~= "group" then
                forgottenOptions[#forgottenOptions + 1] = name .. "/" .. key
            else
                reportForgotten(name .. "/" .. key, option.args)
            end
        end
    end
end

-- Settings without a place in the layout (reported with Debug on, checkOptionsLayout)
forgottenOptions = {}

-- Builds Addon.Options from the layout: called once the groups are complete (ConstructDefaultsAndOptions)
--   addons  the group with a page for each other addon
function buildOptionsLayout(addons)
    local tabs = Addon.Options.args.Tabs.args
    groups = {
        Settings = tabs.Settings, Looks = tabs.Looks, Display = tabs.Display, CompassHUD = tabs.CompassHUD,
        Heading = tabs.Heading, Speech = tabs.Speech, Glow = tabs.Glow, Font = tabs.Display.args.PointerFontGroup,
        Target = SupertrackerOptions.args.General, Pointers = SupertrackerOptions.args.Pointers,
        Presets = SupertrackerOptions.args.Presets,
        GroupSettings = GroupOptions.args.Settings, GroupIcons = GroupOptions.args.GroupMarkers,
        Party = GroupOptions.args.GroupTexts.args.Party, Raid = GroupOptions.args.GroupTexts.args.Raid,
        Shared = SharedMarkerOptions, Key = SupertrackKeybindOptions, MinimapIcons = POITrackOptions,
    }
    tabs.Display.args.PointerFontGroup = nil
    -- (the on/offs and full names of party and raid are defined together)
    local settings = groups.Settings.args
    for _, key in ipairs({ "GroupShowParty", "GroupPartyFullName", "GroupShowRaid", "GroupRaidFullName" }) do
        settings[key] = groups.GroupSettings.args[key]
        groups.GroupSettings.args[key] = nil
    end
    pointerChooser.order = 5
    groups.Pointers.args.Chooser = pointerChooser

    local pages = {}
    local order = 0
    for _, spec in ipairs(layout) do
        order = order + ORDER_STEP
        if spec.addons then
            addons.order, addons.name = order, "Addons"
            for _, page in pairs(addons.args) do page.order = ADDON_PAGE_ORDER end -- (A to Z)
            pages.Addons = addons
        elseif spec.key and not spec.profiles then
            local page = makeGroup(spec, order)
            page.get, page.set = page.get or profileGet, page.set or profileSet
            pages[spec.key] = page
        elseif spec.profiles then
            spec.order = order
        end
    end
    pages.QuestAreas.args.ToRoute.hidden = function() return not glowAvailable() end -- (nothing there then)
    connectFeatures(pages)
    for name, group in pairs(groups) do reportForgotten(name, group.args) end
    Addon.Options.args = pages
    groups = nil
end

-- The profiles page is added after the others (see ConstructDefaultsAndOptions)
function addProfilesPage(group)
    for _, spec in ipairs(layout) do
        if spec.profiles then
            group.order = spec.order
            Addon.Options.args[spec.key] = group
        end
    end
end

-- The sidebar now: { header = name } and { name, path }, the addons' pages A to Z. Pages that can't be
-- shown (an addon that isn't loaded) are in it; the window leaves them out.
function optionsSidebar()
    local list = {}
    for _, spec in ipairs(layout) do
        if spec.title then
            list[#list + 1] = { header = spec.title }
        elseif spec.addons then
            local args = Addon.Options.args.Addons.args
            local keys, names = sortedOptionKeys(args, { "Addons" })
            for _, key in ipairs(keys) do
                list[#list + 1] = { name = names[key], path = { "Addons", key } }
            end
        else
            list[#list + 1] = { name = spec.name, path = { spec.key } }
        end
    end
    return list
end

-- Whether there is a page under Addons (the options mention those pages only then)
function anyAddonPage()
    for key, page in pairs(Addon.Options.args.Addons.args) do
        if not isOptionLeftOut(page, { "Addons", key }) then return true end
    end
    return false
end

-- With Debug on: a setting that was added without a place in the layout
function checkOptionsLayout()
    if #forgottenOptions > 0 then
        Addon.DEBUG:Info("Settings missing in the options (OptionsLayout.lua)", table.concat(forgottenOptions, ", "))
    end
end
