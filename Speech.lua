-- Text to speech for accessibility: reads out the marker the player is facing (the minimap icon
-- closest to the heading, or the supertracked target) when it changes.
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local math, ipairs = math, ipairs
local GetTime = GetTime
local HBD = LibStub("HereBeDragons-2.0")
-- SpeakText(voiceID, text, rate, volume, allowOverlappedSpeech), the same on all game versions
local SpeakText = C_VoiceChat and C_VoiceChat.SpeakText
local GetTtsVoices = C_VoiceChat and C_VoiceChat.GetTtsVoices
local GetVoiceOptionID = C_TTSSettings and C_TTSSettings.GetVoiceOptionID

local GAME_VOICE = -1 -- SpeechVoice: the voice chosen in the game's text to speech settings

local speech = {
    candidate = nil, -- marker faced right now
    name = nil,      -- its name then
    since = 0,       -- since when it is faced
    spoken = nil,    -- marker read out last; read again only after facing something else
}

function speechAvailable()
    return SpeakText ~= nil
end

-- For the "Use text to speech" options on other pages
function speechOn()
    return speechAvailable() and Options.SpeechEnabled and true or false
end

-- Options values: the game's voice first, then every voice the system offers.
function getSpeechVoices()
    local list = { [GAME_VOICE] = "Game's selected voice" }
    for _, voice in ipairs(GetTtsVoices and GetTtsVoices() or {}) do
        list[voice.voiceID] = voice.name
    end
    return list
end

function speakText(text)
    if not (SpeakText and text) then return end
    local voice = Options.SpeechVoice
    if voice == GAME_VOICE or voice == nil then
        voice = GetVoiceOptionID and GetVoiceOptionID(0) or 0
    end
    SpeakText(voice, text, Options.SpeechRate, Options.SpeechVolume, false)
end

local function textFor(name, distance)
    if not Options.SpeechDistance or not distance then return name end
    local value = math.floor(distance * (Options.UseMeters and 0.9144 or 1) + 0.5)
    return name .. ", " .. value .. (Options.UseMeters and " meter" or " yard") .. (value == 1 and "" or "s")
end

-- With "Only names shown on the compass": whether a name text is visible right now (its icon
-- shown, and its name not hidden by the texts settings or the texts visibility angle).
local function nameShown(frame, text)
    if not Options.SpeechOnlyShownNames then return true end
    return frame and frame:IsShown() and text and text:IsShown() or false
end

-- Called on every HUD update, after the markers are placed and their texts decided (updateHUD).
function updateSpeech()
    if not (Options.SpeechEnabled and SpeakText and player.angle) then return end
    local limit = math.rad(Options.SpeechDegrees)
    local candidate, name, distance

    -- the supertracker pointers: the game's tracked target, and TomTom's arrow target while its
    -- pointer is shown (not when hidden as a duplicate of the game's target)
    local game = Options.SpeechSupertracked and shownGameTarget
    local arrow = Options.SpeechTomTomArrow and supertrackTargets[tomTom]
    arrow = arrow and arrow.track and arrow.frame and arrow.frame:IsShown() and arrow
    -- the corpse pointer while the player is a ghost
    local body = Options.SpeechSupertracked and supertrackTargets[corpse]
    body = body and body.track and body.frame and body.frame:IsShown() and body
    if game or arrow or body then
        for _, target in ipairs({ game or false, arrow or false, body or false }) do
            if target and target.text and target.x and target.y
                and nameShown(target.frame, target.frame and target.frame.QuestText) then
                local angle = relativeAngle(target.instance, target.x, target.y)
                if angle and math.abs(angle) <= limit then
                    limit = math.abs(angle)
                    candidate, name = target, target.text
                    distance = HBD:GetWorldDistance(target.instance, player.x, player.y, target.x, target.y)
                end
            end
        end
    end
    -- the Polestar pointer: faced where it is on the compass (it shows the way along the walking
    -- path, not straight at its target), its distance Polestar's own
    local star = Options.SpeechPolestar and supertrackTargets[polestar]
    star = star and star.track and star.frame and star.frame:IsShown() and star
    if star and star.text and star.shownAngle and math.abs(star.shownAngle) <= limit
        and nameShown(star.frame, star.frame.QuestText) then
        limit = math.abs(star.shownAngle)
        candidate, name = star, star.text
        -- an escort or a gathering area (Polestar's hints): its first line too, read once when it comes
        if star.polestarNote then name = name .. ". " .. (star.polestarNote:match("^[^\n]+") or star.polestarNote) end
        distance = star.frame.ownDistance or pointerDistance(star.frame)
    end

    -- marker sources (minimap icons, Questie, gathering) with text to speech on
    for _, module in ipairs(markerModules) do
        local node = markerModuleHeading(module, "Speech")
        if node and node.name and node.frame:IsShown() and math.abs(node.angle) < limit
            and nameShown(node.frame, node.frame.Title) then
            limit = math.abs(node.angle)
            candidate, name, distance = node, composeName(markerTitle(module, node), true), node.distance
        end
    end

    local now = GetTime()
    -- (a new name counts as a new marker: the Polestar pointer keeps its target entry when it
    -- leads to the next stop)
    if candidate ~= speech.candidate or name ~= speech.name then
        if name ~= speech.name and candidate == speech.spoken then speech.spoken = nil end
        speech.candidate, speech.name, speech.since = candidate, name, now
        if not candidate then
            -- facing nothing: the same marker is read again when turned to
            speech.spoken = nil
        end
        return
    end
    if candidate and candidate ~= speech.spoken and now - speech.since >= Options.SpeechDelay then
        speech.spoken = candidate
        speakText(textFor(name, distance))
    end
end
