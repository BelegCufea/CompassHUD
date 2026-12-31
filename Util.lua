-- Helpers: rounding, POI cache, atlas lookups, strata levels, minimap icon filters.
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local pairs, ipairs, type = pairs, ipairs, type
local math, table = math, table

local GetMapInfo = C_Map.GetMapInfo
local GetBestMapForUnit = C_Map.GetBestMapForUnit
local GetMapChildrenInfo = C_Map.GetMapChildrenInfo
local GetAreaPOIForMap =  C_AreaPoiInfo.GetAreaPOIForMap
local GetDelvesForMap =  C_AreaPoiInfo.GetDelvesForMap
local GetEventsForMap =  C_AreaPoiInfo.GetEventsForMap
local GetAreaPOIInfo = C_AreaPoiInfo.GetAreaPOIInfo
local GetQuestHubsForMap = C_AreaPoiInfo.GetQuestHubsForMap
local GetDragonridingRacesForMap = C_AreaPoiInfo.GetDragonridingRacesForMap
local GetAtlasInfo = C_Texture.GetAtlasInfo

strataLevels = {
    "BACKGROUND",
    "LOW",
    "MEDIUM",
    "HIGH",
    "DIALOG",
    "FULLSCREEN",
    "FULLSCREEN_DIALOG",
    "TOOLTIP",
}

function round(n, decimals)
    local power = 10 ^ (decimals or 0)
    return math.floor(n * power + 0.5) / power
end

function getContinentMapID()
    local mapID = GetBestMapForUnit("player")
    if not mapID then return nil end

    while true do
        local mapInfo = GetMapInfo(mapID)
        if not mapInfo or mapInfo.mapType <= Enum.UIMapType.Continent then
            return mapID
        end

        mapID = mapInfo.parentMapID
        if not mapID or mapID == 0 then return nil end
    end
end

function cacheMapPOIs(mapPOIs, poiType, uiMapID)
    if mapPOIs and #mapPOIs > 0 then
        for _, poiID in ipairs(mapPOIs) do
            if poiID then
                local poi = GetAreaPOIInfo(uiMapID, poiID)
                -- GetAreaPOIInfo may return nothing: skip that POI
                if poi then
                    if not poiCache[poi.areaPoiID] then
                        poiCache[poi.areaPoiID] = {}
                    end
                    poiCache[poi.areaPoiID][uiMapID] = {
                        poiType = poiType,
                        poi = poi
                    }
                end
            end
        end
    end
end

function cachePOIs()
    local continentID = getContinentMapID()
    if continentID and not poiCacheContinents[continentID] then
        local childrenInfo = GetMapChildrenInfo(continentID, 3, true)
        if not childrenInfo or #childrenInfo == 0 then
            return
        end
        for _, childInfo in ipairs(childrenInfo) do
            local uiMapID = childInfo.mapID
            if uiMapID and uiMapID > 0 then
                cacheMapPOIs(GetAreaPOIForMap(uiMapID), poiTypeEnum.OTHER, uiMapID)
                cacheMapPOIs(GetDelvesForMap(uiMapID), poiTypeEnum.DELVE, uiMapID)
                cacheMapPOIs(GetDragonridingRacesForMap(uiMapID), poiTypeEnum.RACE, uiMapID)
                cacheMapPOIs(GetEventsForMap(uiMapID), poiTypeEnum.EVENT, uiMapID)
                cacheMapPOIs(GetQuestHubsForMap(uiMapID), poiTypeEnum.HUB, uiMapID)
            end
        end
        poiCacheContinents[continentID] = true
    end
end

-- The textures a list offers. Another addon's own texture is only in the lists of its pointer (on its
-- page under Tracking), and where it was chosen before.
--   current      the texture chosen now
--   pointerType  the pointer type the list is for (nil: none, e.g. party and raid members)
local function isTextureOffered(texture, current, pointerType)
    return not texture.addonPointer or texture.addonPointer == pointerType or texture.atlasID == current
end

function getPointerAtlasIDs(current, pointerType)
    local atlasIDs = {}
    for key, value in pairs(pointerTextures) do
        if isTextureOffered(value, current, pointerType) then atlasIDs[value.atlasID] = key end
    end
    return atlasIDs
end

function getSortedPointerAtlasIDKeys(current, pointerType)
    local sorting = {}
    local sortedKeys = {}
    for key, value in pairs(pointerTextures) do
        if isTextureOffered(value, current, pointerType) then
            table.insert(sortedKeys, {key = value.atlasID, value = key})
        end
    end
    table.sort(sortedKeys, function(a, b) return a.value < b.value end)
    for _, entry in ipairs(sortedKeys) do
        table.insert(sorting, entry.key)
    end
    return sorting
end

function getPointerTextureByAtlasID(atlasID)
    for _, pointerTexture in pairs(pointerTextures) do
        if pointerTexture.atlasID == atlasID then
            return pointerTexture
        end
    end
    return nil
end

-- A pointer texture is an atlas name or, for a few, a texture file (a path, e.g. Shortest Path's
-- pin): both are kept in the same settings (atlasID, atlasAltID).
function isTexturePath(atlasID)
    return type(atlasID) == "string" and atlasID:find("\\", 1, true) ~= nil
end

local function near(a, b) return math.abs(a - b) < 0.01 end

-- Whether a marker's texture is one of the game's square, button-like icons (items, spells,
-- rewards): a file of Interface\Icons, or a file number (how the game hands out those icons).
-- Atlases and other files (an addon's own pins) have a shape of their own. "Round icons" shows
-- the square ones round with a ring, like world quest rewards.
-- texCoords ({ left, right, top, bottom }): an icon is used whole or trimmed evenly on every side
-- (e.g. 0.1-0.9 to lose its border); other coordinates are a piece of a texture sheet, e.g. an
-- atlas handed over as its file number and coordinates (HandyNotes_WarWithin), not an icon.
function isSquareIcon(texture, texCoords)
    local icon = type(texture) == "number"
        or type(texture) == "string" and texture:lower():gsub("/", "\\"):find("^interface\\icons\\") ~= nil
    if not icon then return false end
    if not texCoords then return true end
    local left, right, top, bottom = texCoords[1], texCoords[2], texCoords[3], texCoords[4]
    if not (left and right and top and bottom) then return true end
    return left < 0.25 and near(left, top) and near(right, bottom) and near(left, 1 - right)
end

-- The texture a pointer type shows: its setting, or while that is a texture file whose addon is not
-- loaded (not in pointerTextures, e.g. Shortest Path's pin with Shortest Path disabled) the type's
-- default texture instead. The setting is kept, so the file is back when the addon is.
local FALLBACK_ATLAS = "Rotating-MinimapGuideArrow"
function usablePointerAtlas(atlasID, pointerType)
    if not isTexturePath(atlasID) or getPointerTextureByAtlasID(atlasID) then return atlasID end
    local pointer = pointerType and Options.Pointers[pointerType]
    local presets = texturePresets[defaultTexturePreset]
    local preset = pointer and presets[pointer.value]
    local reference = preset and preset.reference and presets[preset.reference]
    local default = preset and (preset.atlasIDavailable or (reference and reference.atlasIDavailable))
    if default and not isTexturePath(default) then return default end
    return FALLBACK_ATLAS
end

-- Shows a pointer texture (atlas or file) on a texture object; with 'pointerType', a file that is
-- not available shows the type's default texture (usablePointerAtlas).
function setPointerAtlas(texture, atlasID, pointerType)
    if pointerType then atlasID = usablePointerAtlas(atlasID, pointerType) end
    if isTexturePath(atlasID) then
        texture:SetTexture(atlasID)
    else
        texture:SetAtlas(atlasID)
    end
end

function getAtlasTexture(atlasID)
    -- (a texture file only while its addon is loaded: no preview of a missing file)
    if isTexturePath(atlasID) then return getPointerTextureByAtlasID(atlasID) and atlasID or nil end
    local atlasInfo = GetAtlasInfo(atlasID)
    if not atlasInfo then return nil end
    return atlasInfo.file
end

function getAtlasCoords(atlasID)
    if isTexturePath(atlasID) then return {0,0,0,1,1,0,1,1} end
    local atlasInfo = GetAtlasInfo(atlasID)
    if not atlasInfo then return {0,0,0,1,1,0,1,1} end
    return {
        atlasInfo.leftTexCoord,
        atlasInfo.topTexCoord,
        atlasInfo.leftTexCoord,
        atlasInfo.bottomTexCoord,
        atlasInfo.rightTexCoord,
        atlasInfo.topTexCoord,
        atlasInfo.rightTexCoord,
        atlasInfo.bottomTexCoord
    }
end

function getStrateLevels()
    local values = {}
    for i, v in ipairs(strataLevels) do
        values[v] = i .. " - " .. v
    end
    return values
end

-- Mirrors the world map's flight point filter: hide nodes belonging to the opposite faction.
-- WoW: Forever's map draws no flight points, and its node list still has later expansions' ones that
-- are not in its world: the neutral Eastern Plaguelands towers (every real node there belongs to one
-- faction, shared places have one node per faction) and old nodes named "zzOLD...".
function isTaxiNodeUsable(taxi)
    local faction = taxi.faction
    if IS_FOREVER then
        if faction == (Enum.FlightPathFaction and Enum.FlightPathFaction.Neutral or 0) then
            return false
        end
        if type(taxi.name) == "string" and taxi.name:sub(1, 5) == "zzOLD" then
            return false
        end
    end
    if not faction or not Enum.FlightPathFaction then
        return true
    end
    -- A character without a faction yet (e.g. a new Pandaren) is shown every node instead of none
    local playerFaction = UnitFactionGroup("player")
    if playerFaction ~= "Horde" and playerFaction ~= "Alliance" then
        return true
    end
    if faction == Enum.FlightPathFaction.Horde then
        return playerFaction == "Horde"
    elseif faction == Enum.FlightPathFaction.Alliance then
        return playerFaction == "Alliance"
    end
    return true
end


function getPOIFrackWQFilter()
    local list = {}
    list["None"] = "None"
    list["All"] = "All"
    list["Tracked"] = "Tracked"
    if WorldQuestTrackerAddon then
        list["WQTracker"] = "World Quest Tracker (WQT)"
    end
    return list
end
