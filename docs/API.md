# CompassHUD API for addon authors

CompassHUD can show markers from other addons on the compass: your addon says where its markers
are, and CompassHUD does the rest. It draws them along the strip, with their name, distance and
time to arrive, fades them by distance, and hides them beyond the scanning radius. They also work
with the tracking key and text to speech, and get a settings page of their own under
**Addons**.

CompassHUD's own TomTom, Questie, HandyNotes and gathering markers are built with exactly this
interface (see [Markers/](../Markers)), so it is the same one the addon itself relies on.

- [Quick start](#quick-start)
- [Version promise](#version-promise)
- [CompassHUD.RegisterMarkerSource](#compasshudregistermarkersourcedef)
- [The scan](#the-scan)
- [Markers](#markers)
- [The handle](#the-handle)
- [Your own settings](#your-own-settings)
- [Shared settings](#shared-settings)
- [Errors](#errors)
- [Other entries](#other-entries)

## Quick start

A complete addon: [docs/example/CompassHUDExample](example/CompassHUDExample). Copy its folder into
`Interface\AddOns`, restart the game, and turn it on in CompassHUD's options under
`Addons → Example`.

```toc
## Interface: 120107
## Title: My Markers
## OptionalDeps: CompassHUD
```

```lua
local compass = CompassHUD
if not (type(compass) == "table" and compass.API_VERSION == 1) then return end

local source
source = compass.RegisterMarkerSource({
    id = "MyMarkers",              -- unique; use your addon's name
    name = "My Markers",           -- name of its options page
    description = "Shows my markers.",
    scan = function(scan)
        for key, point in pairs(MyAddon.points) do
            -- keep a marker already added; new ones are added
            if not scan:Get(key) then
                scan:Add(key, {
                    mapID = point.mapID, mapX = point.x, mapY = point.y, -- 0-1 on that map
                    texture = "Interface\\Icons\\INV_Misc_QuestionMark",
                    name = point.title,
                })
            end
        end
        -- markers not reported by this scan are removed
    end,
})
```

`## OptionalDeps: CompassHUD` (or `## Dependencies:`) makes the game load CompassHUD first, so
`CompassHUD` exists when your file runs. Register once, when your addon loads.

## Version promise

`CompassHUD.API_VERSION` is `1`. Everything documented on this page stays as it is while the
version is 1: later CompassHUD versions only **add** things (new functions, new optional fields,
new option types). The number goes up only if something documented has to change in a way that
is not an addition. So check `CompassHUD.API_VERSION == 1`, and check for a newer addition by its
presence (`if scan.SomethingNew then ...`) or by `CompassHUD.API_MINOR`, which goes up with every
addition:

| `API_MINOR` | Added |
|---|---|
| nil | CompassHUD 3.0.0 and older |
| 1 | [Names in parts](#names-in-parts) and their toggles (`nameRules`) |

Anything not on this page (other fields of `CompassHUD`, the marker tables' other fields, the
frames) is CompassHUD's own and may change in any version.

## CompassHUD.RegisterMarkerSource(def)

Registers a marker source and returns its [handle](#the-handle). Errors in `def` (missing `id` or
`scan`, an `id` already in use, ...) raise a Lua error right away, so they show while you develop.

| Field | Type | |
|---|---|---|
| `id` | string, required | Letters and digits, starting with a letter. Names your settings (`<id>Enabled`, `<id>Radius`, ...), so it must stay the same between versions of your addon. Use your addon's name. |
| `scan` | function(scan), required | Reports the markers around the player, see [The scan](#the-scan). |
| `name` | string | Name of the options page and of the Speech toggle (default: `id`). |
| `description` | string | Text at the top of the options page. |
| `enabledDesc` | string | Tooltip of the page's `Enabled` checkbox. |
| `what` | string | What one marker is, in the options' texts, e.g. `"waypoint"` ("Scanning radius: only waypoints within this distance ..."). Default `"marker"`. |
| `titleHeader` | string | Heading of the name text's settings on the Texts tab. Default `"Name"`. |
| `isAvailable` | function() → boolean | Whether the data your markers come from is there right now. While false, no scans, no markers and no options page. |
| `title` | function(marker) → string or [parts](#names-in-parts) | The name text shown and read out. Default: the marker's `name`. Called when a marker is added and when settings change. |
| `supertrack` | function(marker) → boolean | The [tracking key](#the-tracking-key) pressed on one of your markers: return true when you handled it yourself. |
| `bypassesRadius` | function(marker) → boolean | True: the marker is drawn (and can be the faced one) beyond the scanning radius. |
| `staysOnHUD` | function(marker) → boolean | True: when the marker is outside the compass's field of view, it stays at the compass's edge on its side, as the pointers can (with the small arrow while the player has `Arrow at the edge` on). For one marker that leads somewhere, e.g. CompassHUD's Polestar leg end. Added in CompassHUD 2.5.0. |
| `defaults` | table | Your defaults for [shared settings](#shared-settings), e.g. `{ Radius = 0 }`. Unknown names are ignored. |
| `options` | list | [Your own settings](#your-own-settings) on the options page. |
| `nameRules` | list | Toggles for the [parts of your names](#names-in-parts). |
| `speech` | table | `{ name, desc, default }`: the source's text to speech option, `Use text to speech` on its own options page and under the source's name on the Speech page (`What to read out`). `name` is added to both labels in brackets, `desc` replaces the description; it starts off unless `default = true`. |

A new source is **off** until the player turns it on (`Enabled` on its options page). Scans
don't run inside instances (dungeons, raids, ...), where the compass is hidden.

## The scan

`scan(scan)` runs every `Interval` HUD updates while the source is on and available (first on the
next update after registering, and again after [`Rescan`](#the-handle)). It reports the markers
that should exist now; any marker it does not report (with `Get` or `Add`) is removed afterwards.

The `scan` object contains the player's position:

| Field | |
|---|---|
| `scan.uiMapID` | The player's map (HereBeDragons' `GetPlayerZone()`). |
| `scan.mapX`, `scan.mapY` | The player's position on that map (0-1). |
| `scan.x`, `scan.y` | The player's world position (yards, HereBeDragons world coordinates). |
| `scan.instance` | The player's world instance (continent) ID. |
| `scan.radius` | The scanning radius in yards. When the player set it to 0 (whole zone), this is the fading distance instead. Markers beyond it are not drawn, so you may report only what is within it, or everything. |

It also provides the calls that report markers. Each marker has a `key`: any value except nil
that identifies it, e.g. an ID, a string or a table of yours.

| Call | |
|---|---|
| `scan:Get(key)` | The marker added under `key` by an earlier scan, which this scan keeps; nil if there is none. A marker added while the player was on another map is dropped (nil): add it again. |
| `scan:Add(key, fields)` | Adds the marker `fields` (see [Markers](#markers)) under `key`, replacing one with the same key. Returns the marker, or nil when its place is not on the player's continent. |
| `scan:Move(key, x, y)` / `scan:Move(key, mapX, mapY, mapID)` | Moves the marker: world coordinates, or map coordinates (0-1) on `mapID`. Returns false if the new place is not on the player's continent (the marker stays where it was). |
| `scan:Remove(key)` | Removes the marker right away (not needed in a scan: unreported ones are removed anyway). |

The usual pattern: `if not scan:Get(key) then scan:Add(key, {...}) end`. Adding again is how a
marker changes its icon or name; `Get` alone keeps it as it is.

## Markers

The table given to `scan:Add` becomes the marker. Its fields:

| Field | |
|---|---|
| `mapID`, `mapX`, `mapY` | Its place: map coordinates (0-1) on `mapID`. A map pin set by the tracking key goes on this map. |
| `x`, `y` | Or its place in world coordinates (yards, HereBeDragons) on the player's continent, when there is no `mapID`. After `Add`, `x` and `y` always hold the world position. |
| `atlas` | Icon: an atlas name, |
| `texture` | or a texture path or file ID (a question mark when neither is given). |
| `texCoords` | `{ left, right, top, bottom }`: a part of the texture (e.g. an icon sheet). |
| `color` | `{ r, g, b, a }` (0-1): the icon's tint. |
| `scale` | Size of this icon relative to the source's `Scale` setting (default 1). |
| `circle` | true: a round icon with a border. |
| `ring` | `{ r, g, b, a }` (0-1): a ring of that color behind the icon, to make one marker stand out (e.g. CompassHUD's Polestar leg end). Added in CompassHUD 2.5.0. |
| `name` | The name text (unless `title` says otherwise) and what speech reads out. A line break (`"\n"`) in it, or in what `title` returns, starts a new line, e.g. `"Quest\nWhat to do"`; where the player shows long names on one line, and in speech, it becomes `": "`. Line breaks work since CompassHUD 2.6.3; before, only the first line is shown. Or a list of [parts](#names-in-parts). |
| `hidden` | true: not drawn, but it can still be the faced marker for the tracking key (e.g. CompassHUD's TomTom source hides the crazy arrow's waypoint, which is shown as a pointer, and the key then clears the arrow). Unlike the other fields, it can be changed at any time on the marker `Get` returns. |
| `questID`, `areaPoiID`, `vignetteGUID` | What the tracking key tracks, see below. |
| `data` | Anything of yours (the marker table is passed to `title`, `supertrack`, `bypassesRadius` and `staysOnHUD`). Keep your own values here: other field names may get a meaning in a later version. |

### Names in parts

Added with `API_MINOR` 1. A name made of several things can be a list of parts instead of a string, in
`name` or as what `title` returns:

```lua
name = {
    { text = "Lost Supplies" },
    { text = "Collect 5 crates", prefix = ": " },
    { text = "Fly to Ironforge", prefix = " (", suffix = ")" },
}
```

On separate lines, each `text` gets a line of its own, without its `prefix` and `suffix`. On one line, and in
speech, they are joined: "Lost Supplies: Collect 5 crates (Fly to Ironforge)". The player chooses which.

- A part can also be just a string. Without a `prefix`, a part is joined with `": "`.
- The first part's `prefix` and `suffix` are never used, and a part without text is left out.
- What belongs on one line is one part: `"Farley (Innkeeper)"`.
- Older versions can't show a list. Send a string there:
  `name = (CompassHUD.API_MINOR or 0) >= 1 and parts or "Lost Supplies: Collect 5 crates"`.

**Toggles for the parts.** List your kinds of parts in `nameRules` and name them in the parts with `rule`. The player
then gets a toggle for each, on your options page and under `Marker settings → Long names`. Turned off, the
part stays on the line before it, joined with its `prefix` and `suffix`.

```lua
nameRules = {
    { key = "Type", name = "Type of icon", desc = "For example, \"Innkeeper\" below \"Farley\".", default = false },
},
title = function(marker)
    return { { text = marker.name }, { text = marker.data.type, prefix = " (", suffix = ")", rule = "Type" } }
end,
```

| Field | |
|---|---|
| `key` | Required. What the parts name in `rule`; keep it the same between versions. |
| `name`, `desc` | The toggle's name and tooltip. |
| `default` | On unless `false`. |
| `needs` | The `key` of a toggle in your [`options`](#your-own-settings): while that one is off, this one is hidden. |

A next stop on the way can use `rule = "Step"` without listing it: it follows CompassHUD's own toggle for that.
A part without a rule always gets its own line.

### The tracking key

The key binding `Track the marker you face` (the `Track with the key` setting on the source's
options page, on by default) acts on the marker closest to the facing direction among all
sources, if it is within the angle the player set (`Tracking key → Facing angle`, 30° to each side
by default) and inside the compass's field of view:

1. your `supertrack(marker)`, if it returns true (e.g. CompassHUD's TomTom source sets the crazy
   arrow);
2. else the game's tracking: the quest (`questID`), the area POI (`areaPoiID`) or the vignette
   (`vignetteGUID`), or a map waypoint at the marker's place, with its name and icon. Pressed
   again on the tracked one, it stops tracking.

## The handle

`RegisterMarkerSource` returns the handle:

| Call | |
|---|---|
| `handle:GetSetting(name)` | A setting of the source: a [shared one](#shared-settings) (`"Radius"`, `"Enabled"`, ...) or [one of your own](#your-own-settings). |
| `handle:GetSetting(name, item)` | For a `multiselect` option: whether `item` is chosen. |
| `handle:Rescan()` | Scan again on the next update, e.g. when your data changed. |

## Your own settings

`options` is a list of settings shown on the source's page (General tab, in list
order; while the source is off, `Enabled` is the only control shown). Each is stored in CompassHUD's profile as `<id><key>`.

| Field | |
|---|---|
| `key` | Required. Its name (letters and digits), not one of the [shared settings](#shared-settings). |
| `type` | Required: `"toggle"` (checkbox), `"select"` (drop-down), `"multiselect"` (a checkbox per item) or `"range"` (a slider; added in CompassHUD 2.5.0). |
| `name`, `desc` | Label and tooltip. |
| `default` | The default value: true/false for a toggle, a key of `values` for a select, a number for a range. For a multiselect, whether an item is chosen until the player changes it (only the player's changes are stored, so new items start at the default). |
| `values` | select and multiselect: `{ [key] = label }`, or a function returning it (called whenever the page is drawn). |
| `min`, `max`, `step`, `isPercent` | range: the slider's ends (default 0 and 1), its step, and `isPercent = true` to show 0.5 as "50%". |
| `disabled` | function(handle) → boolean: hidden while it returns true (greyed out in CompassHUD 2.5), e.g. a setting that only matters while another is on. It is called often, also to try what another setting would show: it must only read. Added in CompassHUD 2.5.0. |
| `section` | A heading above this setting; the ones after it stay under it until the next `section`. Added in CompassHUD 3.0.0 (older versions ignore it). |
| `experimental` | `true` (exactly that) for a setting that may not work well for everybody: a warning triangle before its name (a `multiselect`: before its heading), and its tooltip starts with "Experimental." (don't write that into `desc` yourself). It only marks the setting: choose a safe `default` yourself (a toggle: off). Added in CompassHUD 3.0.0 (older versions ignore it). |
| `onChange` | function(handle): called after the player changed it. |
| `look` | `true` for a setting that changes how the markers look (a size, a color, a ring), not which ones are shown: it becomes part of the looks (shared with `Looks → Export`, set to its default by a ready-made look). Not for a multiselect. Added in CompassHUD 2.6.0 (older versions ignore it). |

A change also asks for a new scan and re-applies the settings (titles are asked again), so most
sources need no `onChange`. Read the value with `handle:GetSetting(key)`.

```lua
options = {
    { key = "ShowDone", type = "toggle", name = "Done ones too", default = false },
    { key = "Kinds", type = "multiselect", name = "Kinds", default = true,
      values = { chest = "Chests", rare = "Rares" } },
},
...
if source:GetSetting("Kinds", "rare") then ... end
```

## Shared settings

Every source has these on its options page, stored as `<id><name>`. A source may set its own
default for any of them in `defaults`, and read them with `GetSetting`.

| Name | Default | |
|---|---|---|
| `Enabled` | false | The source is on. |
| `UseMinimapSettings` | true | Use the settings of `Marker settings → Shared icons` (radius, throttle, hide at the tracked target, position, scale, opacity, texts) instead of the source's own. (The name is from when these were the minimap icons' settings.) |
| `Supertrack` | true | The tracking key acts on its markers. |
| `HideAtTarget` | true | A marker at the place of the game's tracked target is not drawn (the target's pointer is). |
| `Radius` | 1000 | Scanning radius in yards; 0 = the whole zone. |
| `Interval` | 30 | Scan every this many HUD updates. |
| `Offset` | 20 | Vertical position of the markers. |
| `Scale` | 1 | Marker size. |
| `RoundIcons` | true | A marker whose `texture` is one of the game's square icons (a file of `Interface\Icons`, or a file number; whole or with `texCoords` trimming it evenly on every side) is shown round with a ring, as with `circle`. |
| `OpacityMax`, `OpacityMin` | 0.7, 0.2 | Opacity near and at the scanning radius. |
| `OpacityMinRadius` | 100 | Markers closer than this keep `OpacityMax`. |
| `OpacityMaxRadius` | 1000 | The fading distance when `Radius` is 0. |
| `TextsDegrees` | 2.5 | Texts only on the marker faced within this angle; 0 = on every marker. |
| `OpacitySelected` | 1 | Opacity of the marker whose texts are shown. |
| `ShowDistance`, `ShowTTA`, `ShowTitle` | true | Which texts are shown. |
| `DistanceOffset`, `TtaOffset`, `TitleOffset` | 0 | Vertical position of each text. |

The texts' fonts are settings too, but have no defaults of your own.

## Errors

Every call into your functions (`scan`, `title`, `supertrack`, `bypassesRadius`, `staysOnHUD`, `isAvailable`,
`values`, `onChange`) is protected. An error goes to the game's error handler (BugSack shows it)
and does not stop the compass. When a scan fails, the markers it did not get to report stay until
the next scan. After **5 errors** the source is turned off until the next `/reload`, with one line
in the chat.

## Hiding a pointer: CompassHUD.SetPointerVeto(owner, fn)

Hides the pointer of the game's tracked target (a quest, the map waypoint, a map pin or a vignette)
while your addon says so, e.g. the waypoint's pointer while the waypoint is one your addon (or an
addon you know) set, so the way is not shown twice. You decide which target is which; a waypoint
the player set by hand should keep its pointer. The pointers of other addons' targets (TomTom,
Shortest Path, Polestar) cannot be vetoed.

```lua
CompassHUD.SetPointerVeto("MyAddon", function(stType, id, pinType)
    local T = Enum.SuperTrackingType
    if stType == T.UserWaypoint then
        return MyAddon:IsMyWaypoint()      -- compare C_Map.GetUserWaypoint() with your own
    elseif stType == T.Quest then
        return id == MY_QUEST_ID
    end
    -- other types: no veto (nil)
end)
```

- `owner`: a string, your addon's name. One veto per owner: setting it again replaces yours.
- `fn(superTrackingType, id, pinType)`: return `true` to hide the pointer of that target. Pass
  `nil` instead of a function to remove your veto.
- Returns `true`, or `false` when the arguments are wrong (owner not a string, fn neither a
  function nor nil).
- Several addons may set a veto: **any** `true` hides the pointer.

`fn` is asked for each target the game tracks (normally one), with the game's
`Enum.SuperTrackingType`:

| `superTrackingType` | `id` | `pinType` | Pointer (`Tracked target → Pointers`) |
|---|---|---|---|
| `Quest` | the questID | | the quest's pointer (its look depends on the kind of quest) |
| `UserWaypoint` | `nil` (the game gives a waypoint no ID) | | User map pin |
| `MapPin` | the pin's ID | its `Enum.SuperTrackingMapPinType` | POI map pin |
| `Vignette` | the vignette's GUID | | POI map pin |

`id` and `pinType` are what `C_SuperTrack.GetSuperTrackedQuestID`, `GetSuperTrackedMapPin` and
`GetSuperTrackedVignette` return. Other types may be asked later, so return `false` or `nil` for
a type you do not handle.
- A hidden pointer counts as not tracked: no "you're there" effect, no text to speech for it, and
  nothing else (a TomTom waypoint, a minimap icon at the target) is hidden in its favour. The
  game's own marker in the world stays as it is (only a map pin of Polestar's still gets the look
  chosen on CompassHUD's Polestar page), and so does the compass's glow inside a quest's area.
- `fn` is called on every compass update, so keep it cheap (no tables, no searching). An error
  counts as no veto; it is not reported again (with CompassHUD's Debug setting on, the first one
  shows in the chat).

`CompassHUD.RefreshPointers()` updates the pointers now instead of on the next compass update:
call it when your answer changes (your setting changed, the pin changed). It does nothing while
the compass is hidden.

## Is a pointer on? CompassHUD.IsPointerEnabled(kind)

Returns whether one of CompassHUD's pointers is switched on (its `Enabled` setting) in the
current profile: `true` or `false`. It reads the setting only, not whether the pointer is shown
right now (it may be off the compass, on a flight, hidden by its addon, CompassHUD itself may be turned
off, ...). It follows profile
changes and is cheap enough to call from a veto.

Returns `nil` for an unknown kind, for a pointer whose addon is not loaded, and before CompassHUD
has loaded its settings.

`kind` is an `Enum.SuperTrackingType` value for the pointers of the game's targets (the same as
`SetPointerVeto` gets), a name for the others:

| kind | Pointer | Needs |
|---|---|---|
| `Enum.SuperTrackingType.UserWaypoint` | User map pin | |
| `Enum.SuperTrackingType.MapPin`, `.Vignette` | POI map pin (one pointer for both) | |
| `Enum.SuperTrackingType.Corpse` | Corpse | |
| `"tomtom"` | TomTom's crazy arrow | TomTom |
| `"shortestPath"` | Shortest Path Forever's journey | Shortest Path Forever |
| `"polestar"` | Polestar's arrow | Polestar |

`Enum.SuperTrackingType.Quest` gives `nil`: the quest pointer has a setting of its own per kind
of quest.

Example: hide the waypoint's pointer for your own waypoint only while the Polestar pointer shows
the way instead:

```lua
CompassHUD.SetPointerVeto("MyAddon", function(stType)
    return stType == Enum.SuperTrackingType.UserWaypoint
        and CompassHUD.IsPointerEnabled("polestar") and MyAddon:IsMyWaypoint()
end)
```

## Other entries

- `CompassHUD.SupertrackMinimapIcon()`: does what the tracking key does.
- `CompassHUDFrame`: the compass frame, e.g. to anchor to. Its children are not part of this
  interface.
- `CompassHUD.Debug`: CompassHUD's addon object, for inspecting it in DevTool. Not promised:
  anything in it may change.
