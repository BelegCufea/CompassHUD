# Unreleased

## New

- **Overview** (`Overview`): opens first, gives you quick access to the main features, and its top switch turns CompassHUD on or off for the current profile.

## Changed

- **A new options window**: includes search, a Back button and a color picker. Click the minimap button or the AddOn compartment entry to open or close it, or click the compass in Edit Mode.
- **Settings are grouped by task**: start with `Looks`, `Appearance` or `Size & visibility` to change the compass. Your settings carry over, except for the old compass picture (below).
- **Clearer names**: for example, the supertrack keybinding is now called `Track the marker you face`. The search also finds many of the old names.
- **Tracking key** (`Tracking key`): has its own page and picks the marker closest to the direction you're facing, within `Facing angle` (30° to either side by default).
- **Setting the tracking key** (`Tracking key → Track the marker you face`): Esc now cancels, a small x clears the key, and CompassHUD asks before it takes a key that is already in use. A second key set in the game's key bindings stays.
- **Addon settings** (`Addons`): each supported addon you have loaded has its own page. Addons you don't have loaded aren't mentioned anywhere.
- **Questie** (`Addons → Questie → Quest areas`): the game's quest areas can stay visible for the glow even with Questie markers off.
- **Look and texts** (`Minimap icons` and the icons under `Addons`): shows a summary of the shared settings. Turn off `Use shared marker settings` to customize those markers.
- **Feature switches**: are now at the top of their page, tab or section, and turning a feature off hides its settings.
- **TomTom** (`Addons → TomTom`): `Waypoints` and `Crazy arrow` have separate switches on their own tabs.
- **Polestar** (`Addons → Polestar`): settings are grouped under `Arrow`, `Leg end`, `Destination`, `Map pin` and `Minimap icons`. `Map pin` has the look of Polestar's map pin, which also works with the arrow off.
- **Icon presets** (`Tracked target → Icon presets`): have their own tab with a preview, and `Use these icons` (was `Set`) asks first and leaves the TomTom, Polestar and Shortest Path pointers unchanged.
- **Shortest Path's pin and Polestar's arrow as icons**: are only offered for their own pointers. Existing choices are kept.
- **Copy settings from** (`Tracked target → Pointers`): is now at the top of each kind of target and asks whether to copy the icon, the texts or both.
- *For addon authors*: each marker source has a speech switch on its own page and under `Speech`, with `speech.name` in parentheses. An option can have a heading above it (`section`) and a warning mark (`experimental`) ([docs/API.md](docs/API.md)).

## Removed

- **The old compass picture** (`Custom HUD → Use Custom compass` turned off): you get the default letters, degree numbers and ticks instead, which you can customize under `Appearance → Directions`. Custom picture paths in saved settings are no longer supported.

## Fixed

- **Profiles** (`Profiles`): switching to a profile with another compass size no longer moves the compass away from its saved position.
- **TomTom's crazy arrow** (`Addons → TomTom → Crazy arrow`): turning the pointer on shows the waypoint the arrow already points to, not only the next one. The pointer also stays when TomTom only hides a waypoint's map icons, or when TomTom's arrow stays on your corpse. With the pointer off, the arrow's waypoint is an ordinary marker.
- **Pointers turned off** (`Tracked target → Pointers`): no longer change the icon on the waypoint diamond.
- **WaypointUI** (`Addons → WaypointUI`): its own icon comes back right away when CompassHUD stops replacing it.
- **Tracking key** (`Tracking key`): warns you if you try to change it in combat, and the old key stays if the game rejects a new one. It also works from your current position while the compass is hidden.
- **Arrow at the edge** (`Marker settings → Size & edges`): is now available when an addon's markers can stay at the edge, even if pointers don't.

# v2.6.3 (31.12.2026)

## New

- **Long names on separate lines** (`Appearance → Pointer font → Long names below the compass` / `above the compass`): on pointers and markers, the quest, what to do and the next stop or route step have a line each. Below the compass this is on by default, above it names stay on one line. `Separate lines, wrap long ones` continues lines longer than `Max title width` on the next one instead of cutting them off.

## Fixed

- **Questie icons** (`Tracking → Questie`):
  - A grey `!` turns yellow on the compass too when you reach the quest's level.
  - Quests started by an item or object show the quest's `!` instead of a plain loot bag or cogwheel.
  - Objectives only your party members still need are called "Party objective", and the supertrack keybind sets a map waypoint there when you don't have the quest.
  - NPCs and objects shown on the map from Questie's Journey no longer have "(any)" after the name.
- **Polestar's map pin with WaypointUI** (`Tracking → Polestar → Arrow → General → Hide the map pin pointer of Polestar's pin`): the Map Pin pointer no longer sometimes stays next to the Polestar pointer.
- **Arrival time catches up quickly**: after switching to another quest or turning round toward the target, it no longer stays far too long for up to 45 seconds.
- **Shortest Path Forever without TomTom**: no more Lua error at login, and switching profiles updates the compass again.
- **Shortest Path pointer** (`Tracking → Shortest Path`): it follows the new path when Shortest Path changes only the bends on the way.

## Misc

- Updated LibSharedMedia library

# v2.6.2 (18.12.2026)

## New

- **Polestar destination** (`Tracking → Polestar → Destination`, off by default): a marker at the goal of Polestar's whole trip, also while the trip first goes by flight master, boat or portal.
- **Polestar's map pin in Polestar's look** (`Tracking → Polestar → Arrow → Textures → Re-texture SuperTracker`, on by default): when Polestar sets the game's map pin, the SuperTracker diamond and WaypointUI's waypoint show Polestar's icons and colors, with a travel icon at each stop of the route.

## Fixed

- **Polestar leg end** (`Tracking → Polestar → Leg end`): it now really shows where the leg under way ends (the flight master, dock or portal), not the trip's goal, with Polestar's icon for how the trip goes on from there.

## Misc

- Updated Ace3 library

# v2.6.1 (17.12.2026)

## New

- **Hide while an NPC window is open** (`Settings`, off by default): the compass hides while you use an auction house, merchant, bank, mailbox, trainer or another NPC window.
- **Polestar's hints on the Polestar pointer** (`Tracking → Polestar → Arrow → General`): like Polestar's arrow, the pointer now shows an arrow up or down in front of the distance when the target is on another floor. Inside a gathering area it shows the profession's icon and what to do there, and while the character you escort is in sight it shows "Stay with her". Each one has its own toggle (`Floor hint`, `Gathering areas`, `Escorts`), all on by default.
- **Steadier direction for the Polestar pointer** (`Tracking → Polestar → Arrow → General`, experimental, off by default): the pointer follows where Polestar's walking path leads over the next yards (`Look ahead`), so it no longer sways on a straight road.

## Changed

- **Larger options window**: the options opened from the minimap button, the addon compartment or Edit Mode now open in a bigger window (1000×680 instead of 700×500), so more of the settings fit at once.

# v2.6.0 (14.12.2026)

## New

- **WaypointUI** (`Tracking → WaypointUI`): WaypointUI's icon for your tracked target shows the pointer's texture, for pointer types with `Re-texture SuperTracker` on. A world quest's reward icon is round with a ring there too, like on the compass.
- **Round icons** (`Tracking → Shared settings → Markers` and `→ Supertrack keybind`): the game's square, button-like icons (item, spell and reward icons, e.g. a HandyNotes rare's loot) are shown round with a ring, on the compass and on the keybind's waypoint. On by default; turn it off for square icons. Telling these icons apart is best effort: an addon's own icon may now and then get rounded too.
- **Hide the map pin pointer of Polestar's pin** (`Tracking → Polestar → Arrow → General`, experimental, off by default): when Polestar sets the game's map pin, its Map Pin pointer is hidden, as the Polestar pointer already shows the way. Your own map pins keep their pointer.
- *For addon authors: another addon can hide the pointer of the game's tracked target (quest, waypoint, map pin, vignette) while it is one the addon set (`CompassHUD.SetPointerVeto`, `CompassHUD.RefreshPointers`; the game's waypoint icon and WaypointUI's then keep their own look), and ask whether a pointer is turned on (`CompassHUD.IsPointerEnabled`), see [docs/API.md](https://github.com/BelegCufea/CompassHUD/blob/master/docs/API.md).*

## Changed

- **Shared settings** (`Tracking → Shared settings`): what all icon sections share is now in one place. The `Markers` and `Texts` tabs hold the settings that `Use minimap icons settings` used to borrow from the minimap icons (the option is now called `Use shared marker settings`); minimap icons use them by default too, and can now have settings of their own (`Minimap icons → Use shared marker settings` off). The `Supertrack keybind` tab holds the keybind and its waypoint textures (before in `Minimap icons → Supertracking`) and lists every icon section the keybind tracks. Your current settings stay as they are.
- **No more greyed-out options**: a setting, box or tab that can't be used right now is hidden instead, and shows up as soon as it applies. For example, a section's own marker settings and `Texts` tab appear only while `Use shared marker settings` is off, and font settings only while `Use custom font` is on.

## Fixed

- **Shared looks include the newer settings** (`Looks → Your own look → Export`): Polestar's arrow and text background, Shortest Path's pin, the "you're there" effect, the in-area distance sign, the party/raid markers in other zones and Polestar's leg end ring and size are now part of a look. Looks exported before still import.
- **Polestar pointer while Polestar is hidden** (`Tracking → Polestar`): when you hide Polestar (its minimap button, the addon compartment, `/polestar hide`), the pointer hides too, also with Polestar's "Keep the arrow when hidden", and Polestar can stop working out the way meanwhile.
- **Quest pointer left behind** (`Supertracker`): when an addon (e.g. Polestar) tracks a map pin in place of your quest, the quest's pointer no longer stays on the compass, stuck at one heading. A pointer another addon hides stays hidden too.
- **Glow and shadow with "Fade toward the edges"** (`Glow`, `Appearance → Shadow`): they now fade smoothly toward the compass's ends, without visible steps (reported by [senrik](https://github.com/BelegCufea/CompassHUD/issues/30)).

# v2.5.0 (11.12.2026)

## New

- **Polestar** (`Tracking → Polestar`, WoW: Forever): Polestar's arrow as a pointer on the compass, and its minimap icons and leg end as markers.
  - The pointer is Polestar's own arrow, drawn by Polestar. Unlike the other pointers, it turns freely toward the target, like Polestar's arrow (`Arrow → Textures → Free rotation`, on by default; off, it points at the compass like the other pointers).
  - It is drawn over the tracked quest's pointer. While one of its texts overlaps another text, each of its texts fades in a small background of its own (`Arrow → Texts → Text background`, `Color`, `Only over other texts`).
  - At a flight master, dock or portal it shows how you travel on; on a trip with more legs the arrival time adds the whole trip's time. `Hide Polestar's arrow` hides Polestar's own arrow, and text to speech reads out where it leads.

## Fixed

- **Shortest Path pointer and future Shortest Path versions** (`Tracking → Shortest Path`): the pointer no longer turns itself off when a new Shortest Path version changes its interface. It keeps working as long as the parts it reads are still there.

# v2.4.0 (8.12.2026)

## New

- **Shortest Path Forever** (`Tracking → Shortest Path`, WoW: Forever): a pointer above the compass follows your journey's walking path, looking a little ahead so it turns smoothly (`Look ahead`), like Shortest Path's direction arrow, with the pin of its own compass.
- **Route provider** (`Supertracker → General → Route provider`): routes can come from FarstriderLib (the default) or Shortest Path Forever, for the tracked target and TomTom's arrow.

## Changed

- **Navigation** (`Supertracker → General`, was `Targets in another zone`): routes now also lead to targets in your own zone, when a flight or a boat gets you there quicker.
- **Tracking** (was `Minimap tracking`, or `Minimap` in CompassHUD's own window): the page holds far more than minimap icons now, so it has a new name, the same everywhere.
- **Lead the way with a route** (`Tracking → TomTom → Crazy arrow`, was `Lead the way with FarstriderLib`): uses the route provider.

# v2.3.0 (7.12.2026)

## New

- **Routes with FarstriderLib** (`Supertracker → General → Targets in another zone`): with the FarstriderLib addon, the pointer to a target in another zone leads you step by step to the flight master, dock or portal you need, e.g. "Fly to Auberdine". This is the new default.
- **Routes for TomTom's arrow** (`Minimap tracking → TomTom → Crazy arrow → Lead the way with FarstriderLib`): the same for the crazy arrow's waypoint in another zone. On by default.

## Changed

- **Targets in another zone** (`Supertracker → General`): one choice instead of `Use map transition for pointers`: the target itself, the game's next exit or portal, or a route. If you had it off, the pointer still points at the target itself.
- **Minimap icon filters greyed out while off** (`Minimap tracking → Minimap icons`): with `Enabled` off, the `Filter` tab and `Hide icon at the tracked target` are greyed out, so it's clear they do nothing until you turn the icons on.

## Fixed

- **Flight points that aren't there** (`Minimap tracking → Minimap icons → Filter`, WoW: Forever): the four Eastern Plaguelands towers and old Riverglades flight points no longer show on the compass.
- **TomTom pointer in another zone**: it now points at TomTom's waypoint instead of the exit the game suggests for its own tracked target.

# v2.2.0 (1.12.2026)

## New

- **Rounded corners and a soft shadow** (`Appearance → Rounded corners`, `Appearance → Shadow`): the compass, heading box and party/raid name plates can have rounded corners; the compass can cast a soft shadow.
- **New looks** (`Looks`): **Soft**, a dark panel with rounded corners and a shadow, and two matching EllesmereUI 10's themes: **EllesmereUI Soft** and **EllesmereUI Class**.
- **Full names of party and raid members** (`Party/Raid → General`, WoW: Forever): first name and surname, or the first name only, set apart for party (default: full name) and raid (default: first name).

## Fixed

- **Quest-area glow corners**: the glow reaching into the compass no longer shows brighter squares in the corners.
- **Your own marker in a raid on WoW: Forever**: you are recognized by unit, not by name, so you no longer get a marker of your own, and a member who shares your first name still gets one.

# v2.1.3 (29.11.2026)

## New

- **The pointer shows when you're there** (`Supertracker → General → When you're there`): within 5 yards of your target, or inside the tracked quest's area, the arrival time reads `Arrived` / `In area`. Optionally a ring or check mark on the pointer.
- **Facing marker settings** (`Appearance → Facing marker`): shape, edge, color, size and offset of the marker in the middle of the compass. The ready-made looks now bring their own.

## Changed

- **Distance from the game**: the pointer for the game's tracked target shows the same distance as the game's own arrow. Inside a quest area it's the distance to the quest's place, marked by a small sign (`Sign before the distance inside a quest area`).
- **Arrival time counts in detours**: it gets longer on winding roads instead of assuming a straight line. The old time: `General → Arrival time for a straight path`.

## Fixed

- **Quest pointer follows the game to another quest area** within about a second, instead of waiting for the next quest update.
- **Questie townsfolk types in your language** (games not in English).

# v2.1.2 (25.11.2026)

## New

- **Glow inset in the looks** (`Options → Looks`): the ready-made looks now set a glow inset, so the glow no longer ends in a hard cut at the compass edge: 10 pixels for the looks without a frame (`Fade`, `Line`, `Horizon`, `Gilded`, `Forever, no frame`), where the cut was most visible, and 6 for the looks with a border. It is applied when you try or keep a look; the glow of your own settings stays as you set it until then.

## Fixed

- **Glow left on after an instance**: when the compass hides in an instance, the glow is cleared too, so it is not still on when the compass shows again.
- **Compass back in the centre after a reload** (reported by [Karge](https://www.curseforge.com/members/karge)): when the game had not placed the compass yet as its settings were applied, an empty position was saved, which put the compass back in the centre on the next login or reload. Such a position is no longer saved, and a compass moved right up to the left or bottom edge of the screen no longer counts as never placed.

# v2.1.1 (17.11.2026)

## New

- **Glow with Questie** (`Options → Glow → Keep the game's quest areas on with Questie`, only shown while Questie is loaded, off by default; suggested by [senrik](https://github.com/senrik)): Questie's icon themes `Questie` and `pfQuest` switch the game's own quest areas off, so there was no area for the glow to react to (only the `Blizzard` theme left them on). With this option the game's quest areas stay on, so the glow works with Questie's icons. The game's own quest markers then also appear on the map and minimap next to Questie's icons. The setting is only written when you switch the option, at login and after you change Questie's icon theme; switching the option off puts back what Questie's theme wants. Nothing is touched without Questie.
- **Glow inset** (`Options → Glow`, for both looks, default 0): how far the glow also reaches inward. The glow stays strongest at the compass's edge and fades out on both sides, outward by `Size` and inward by `Inset`, which looks softer on a compass with a thin line or border along the edge. With 0 it only reaches outward, as before.

# v2.1.0 (16.11.2026)

## New

- **Glow in quest areas** (new, on by default; suggested by [senrik](https://github.com/senrik)): the compass now glows while you are inside the area of a quest, the highlighted area on the map that shows where a quest's objectives are. You see you have arrived without opening the map. The glow fades in when you enter the area and fades out when you leave. After 5 seconds inside it eases down to a weaker glow (not off), so you still know you are in the area without it staying distracting. This is a new feature that is on in every profile, including existing ones; to turn it off, untick `Options → Glow → Glow inside quest areas`.
  - It glows for the supertracked quest (gold) and for your other watched quests (cyan). The game only tells whether you are inside the area of a watched (tracked) quest, so quests you do not track cannot glow. You can turn the other watched quests off, or let them use the supertracked quest's look with `Same as Supertracked`.
  - Each of the two has its own color, size, intensity and pulsing. `Ease off after` and `Ease down to` set when and how far the glow eases down (0 seconds keeps it at full strength). The glow follows `Fade toward the edges` for the background and border.
  - The look of the glow is part of the looks (`Options → Looks`): each ready-made look has glow colors that fit its style, and shared looks carry them. Whether the glow is on, which quests it covers and the easing stay as you set them.
- **Corpse pointer** (suggested by [senrik](https://github.com/senrik)): while you are a ghost, a pointer shows the way to your corpse, like the one for a tracked quest: it stays on the compass at the edge when the corpse is out of sight, with its distance and the time to get there, and is read out with the supertracked target. It is a pointer type of its own (`Options → Supertracker → Pointers → Corpse`), so its look, size and texts can be set or the pointer turned off.

# v2.0.1 (15.11.2026)

## New

- **Fade toward the edges** (`Options → Appearance`; suggested by [EmptyMiraclesAndDeadGods](https://www.curseforge.com/members/emptymiraclesanddeadgods) on CurseForge): the compass and everything on it fades out toward the left and right edge, on its own or with the `CompassHUD gradient` background. Set where the fading starts, the opacity before fading and at the edge, and how it fades (even, slow then faster, fast then slower, slow at both ends). Choose what fades: the background and border, the compass (texture, or the custom compass' letters, degrees and ticks), the edge lines, minimap tracking, the supertracker and party/raid. `Also markers held at the edge` fades the supertracker and party/raid markers that stay at the edge while their target is outside the field of view; turn it off to keep them at full opacity.
- **New looks** with the fading on (`Options → Looks`): `Horizon` (no frame, letters between two thin lines on a faint dark band, all fading away to the sides), `Glass` (a dark band with a thin border, the whole compass fading out) and `Classic gold, fading`.

## Fix

- **While you are dead:** a flight point, map pin, rare (vignette) or waypoint you track was not shown as the supertracker pointer (only your corpse and quests were), and the supertracker keybinding could not untrack it. They now show next to your corpse.
- **Supertracker keybinding:** after moving to another map, it sometimes did nothing on a minimap icon you faced (e.g. a flight point, after stepping out of the Deeprun Tram into Ironforge) until a /reload. Icons that the game lists on several maps (flight points, quests next to your zone) kept the map they were first seen on, and the keybinding skipped them. They now belong to the map you are on.

# v2.0.0 (14.11.2026)

## Good to know

- **Minimap button / broker / AddOn compartment:** left-click now opens the options in a movable window. The game's settings page opens with **right-click**.
- **TomTom waypoints** (if you show them on the compass) now appear at any distance, not only within the scanning radius. Turn off `Minimap tracking → TomTom → Any distance` to hide far ones again.

## New

- **Looks** tab (`Options → Looks`): ready-made looks for the whole compass (frame, letters, fonts, colors, pointer textures), each with a picture. `Try` shows one on the compass right away, then `Keep` it or `Revert` to the look you had, right in its row. A look never changes the compass size, position or what it shows.
  - Looks: `Clean` (flat and dark), `Fade` (no frame, a band fading to both sides), `Line` (no frame or background, a line on top), `Night`, `Classic gold`, `Gilded` (gold lines, no frame), `Forever` and `Forever, no frame` (dark leather, copper and antique gold), `ElvUI` / `EllesmereUI` (shown when that addon is loaded, with its font and colors), and `Original` (CompassHUD's look on a fresh install, also undoes your look changes).
  - `Preview background` (snow, sand, sky, grass, stone, night, ...) shows a plain background behind the compass and its markers, to check how a look reads on different surroundings. It is not saved.
  - `Your own look → Export` shows your current look as text in a window, to copy and share or keep; `Import` takes a look someone shared and tries it (`Keep` / `Revert` as with the other looks). Only the look is shared, never size, position or what the compass shows.
  - `Your own look → Restore` brings back the look you had before you first tried one, even after `Keep`.

  ![Looks](https://i.imgur.com/1GSQnvs.png)
- **Minimap button / broker / AddOn compartment:** left-click opens the options in a window you can drag away from the compass (click again to close it), right-click in the game's settings as before.
- **TomTom waypoints:** `Any distance` (on by default) shows them beyond the scanning radius, as TomTom's minimap does with its edge arrows, also when using the minimap icons settings. Far ones fade to the minimum opacity.
- **TomTom:** the supertracker keybinding now also clears the crazy arrow: press it while facing the TomTom pointer (at any distance). The waypoint stays in TomTom and shows as a marker again, as with `Clear waypoint from arrow` in TomTom's menu.

## Misc

- New libraries for sharing looks as text: AceSerializer-3.0 (Ace3 r1284) and LibDeflate (1.0.2).

## *For developers only*

- *Other addons can show their markers on the compass: `CompassHUD.RegisterMarkerSource`, documented in [docs/API.md](https://github.com/BelegCufea/CompassHUD/blob/master/docs/API.md) with an example addon. CompassHUD's own TomTom, Questie, HandyNotes and gathering markers use it too.*
- *The compass frame is now called `CompassHUDFrame` (it was `CompassHUD`), e.g. for anchoring to it in WeakAuras or a layout addon. `CompassHUD` is now the addon's interface for other addons.*

# v1.9.0 (13.11.2026)

## Good to know

- ⚠️ **The TomTom pointer's settings have moved.** Look for them in **`Minimap tracking → TomTom → Crazy arrow`**, a new page next to Questie and GatherMate2 (shown when TomTom is loaded). The `TomTom` entry under `Supertracker → Pointers` and `Hide duplicate TomTom pointer` under `Supertracker → General` are gone from there. Your settings are kept.
- **Minimap icons:** after you cross into another zone, the previous zone's icons stay until the next scan (as gathering nodes and Questie icons always did), and a changed filter shows on the next scan.

## New

- **HandyNotes** in `Minimap tracking → HandyNotes` (shown when HandyNotes is loaded, off by default): the icons HandyNotes plugins place on the minimap (e.g. MapNotes, the expansion plugins), with the same settings as the other icon sections (uses the `Minimap icons` settings by default).
  - `Plugins`: which plugins appear on the compass (all by default). Plugins turned off in HandyNotes are not shown either.
  - `Icons from nearby zones` (off by default): also the icons of zones and cities around you within the scanning radius, not only of the zone you are in (as HandyNotes' minimap shows them).
  - Names come from the plugins' own data where they provide it; other icons are titled with the plugin's name.
  - `Use supertracker keybinding` (on by default) sets a map waypoint on the icon you face. `Use text to speech` reads it out.
- **TomTom waypoints** in `Minimap tracking → TomTom` (shown when TomTom is loaded, off by default): your TomTom waypoints, with the same settings as the other icon sections (uses the `Minimap icons` settings by default), shown with the icon of TomTom's minimap theme.
  - `Waypoints from other zones` (on by default): also waypoints set on other maps of the continent you are on, e.g. in the zone around a city.
  - The crazy arrow's waypoint is not shown twice: it stays the TomTom pointer.
  - `Use supertracker keybinding` (on by default): the keybind makes the waypoint you face the crazy arrow's target. `Use text to speech` reads it out.
- **TomTom pointer:** `Use TomTom's arrow` (`Crazy arrow` tab, off by default) shows the arrow of TomTom's minimap theme instead of the pointer textures, both in progress and for a turn-in. It points at the compass, and sideways toward the waypoint when the pointer stays at the compass edge.
- **Speech:** `TomTom crazy arrow` (on by default, also on the `Crazy arrow` tab) reads out the crazy arrow's waypoint, and `TomTom waypoints` the other waypoints.

## Fix

- **TomTom pointer:** it now goes away when the crazy arrow's waypoint is cleared in any way (it could stay on the compass), and hides while TomTom hides its arrow, e.g. when the waypoint is on another continent.
- **TomTom pointer:** the turn-in texture is now also used for "Turn in: …" waypoints of TomTom's quest objectives when the game is not in English.

## Misc

- Minimap icons, gathering nodes and Questie icons now share one implementation (marker sources), so other addons' map icons can be added the same way.

# v1.8.0 (10.11.2026)

## Good to know

- **WoW: Forever:** your profile choice may reset once (characters are now told apart by first name *and* surname). The `Default` profile and its settings are not affected.
- **Gathering nodes:** if you show node texts, they now appear only on the node you face. Set `Texts visibility angle` to 0 to show them on every node again.
- **Questie support is experimental:** Questie has no public interface for its icons, so a Questie update may turn it off until CompassHUD is updated.

## New

- **Questie** (suggested by [senrik](https://github.com/senrik)): the icons Questie places on the minimap can be shown on the compass, in `Minimap tracking → Questie` (shown when Questie is loaded, off by default).
  - Which icons appear (available quests, turn-ins, objectives, townsfolk such as innkeepers, trainers or mailboxes) is decided by Questie's own settings and menus.
  - Uses the `Minimap icons` settings by default (scanning radius, update throttle, position, scale, opacity, texts); turn `Use minimap icons settings` off to give Questie its own.
  - `Show the type after the name`, e.g. "Innkeeper Farley (Innkeeper)".
  - `Use supertracker keybinding` (on by default): the minimap icons' supertrack keybind also tracks the Questie icon you face. `Use text to speech` reads it out.

  ![QuestieInAction](https://i.imgur.com/hJeXf5u.png)
- **Speech** tab (accessibility, off by default): reads out the name of what is in front of you on the compass, with the game's text to speech. Each one is read once, when you turn to face it.
  - `What to read out`: the supertracked target, minimap icons, Questie icons and gathering nodes; `Also read out the distance`.
  - `Only read out names shown on the compass` (off by default): read something only while its name is visible, e.g. only the icon showing its texts when a texts visibility angle is set.
  - `Facing angle`, `Delay` (so turning quickly does not read out everything you pass), `Voice` (any voice the game offers), `Rate`, `Volume` and a `Test` button.

  ![Speech](https://i.imgur.com/GxYMsDN.png)
- **Edit Mode** support: while the game's Edit Mode is open, the compass is shown with a highlight (also where it is normally hidden) and can be dragged, even when `Lock compass` is on. Clicking it opens the CompassHUD options.

  ![EditMode](https://i.imgur.com/pf4eOgR.png)
- **Compass size in pixels** (suggested by [senrik](https://github.com/senrik)): `General → Size by: Pixels` shows `Width (pixels)` and `Height (pixels)` (border included, before the overall `Scale`), starting from the current size. `Field of View` then keeps the width and changes how many degrees fit in it.
- **Marker scale** (suggested by [senrik](https://github.com/senrik); `General`): the size of all markers on the compass and their texts. Markers no longer grow or shrink with the compass `Height`; existing profiles keep their current marker size.
- **Quests from your quest log**: a new minimap icon type in `Minimap icons → Filter → Quests` (off by default) for quests that have a place on the current map.
  - `Progress`: all, in progress, or ready to turn in. `Only this zone`. `Icon`: like the supertracker, or the game's quest marks.
  - World quests and bonus objectives keep their own type; the supertrack keybind tracks the quest you face.
- **`Minimap icons → Filter`** tab redesigned, with sub-tabs so nothing needs scrolling:
  - `Places`: one row per icon type with `Any distance` next to it (was the separate `Bypass scanning radius` list).
  - `Quests`, `Flight points` (`Only the closest one`) and `World quests`.
  - Your filter choices are kept; a saved "only ready to turn in" becomes `Progress: Ready to turn in`.

  ![MinimapIconsPlaces](https://i.imgur.com/AyYAzuF.png)
- **GatherMate2 / GatherLite** settings now match the Questie ones: `Use minimap icons settings`, `Hide node at the tracked target`, opacity by distance (`Minimum opacity`, `Maximum opacity`, `Full opacity within`), and on the `Texts` tab `Texts visibility angle` and `Opacity of visible texts`. Opacity stays at 100% by default, so nodes look as before.
  - New, off by default: `Use supertracker keybinding` (track the node you face as a waypoint with its name and icon) and `Use text to speech` (also `Speech → Gathering nodes`).
  - The section is hidden when neither addon is loaded.
- **One icon with texts:** with a `Texts visibility angle` set for minimap icons, Questie or gathering nodes, only one icon of them all shows its texts: the one closest to the direction you are facing.
- **Max title width** (`Appearance → Pointer font`): longer titles of the supertracker, minimap icon and gathering node pointers are cut off with "...", so long quest titles (e.g. with map transition directions) no longer stretch far beyond the compass. 0 (default) = no limit, as before.
- The **General** tab fits without scrolling: related settings sit side by side, with a new `Reset size` button (Scale, Width, Height and Marker scale back to 100%).

## Fix

- A minimap icon set as a waypoint with the supertrack keybind now gives the supertracker pointer its **name** (it was usually lost: the game stores the waypoint position slightly rounded), and with `Minimap icons → Supertracking → Icon texture` also its icon when that is a texture, e.g. world quest rewards.
- Retail: Lua error ("attempt to call a nil value") while tracking an available quest ("!" quest giver) with the world map open. The quest name and position are read from the map's pins in a way that works with the current client, and a future change of the world map can no longer cause an error.
- The HUD is no longer hidden in every instance, only where the game does not give the player facing (dungeons, raids). It should now show in instances that have a facing, e.g. the housing neighborhoods Founder's Point and Razorwing Shore.
- The game's supertracker icon is only changed when the tracked target or its settings change, instead of on every HUD update. This may fix Edit Mode freezing or lagging with Plumber loaded.
- WoW: Forever: characters with the same first name (but a different surname) on one realm shared their profile choice (see *Good to know*).

## Misc

- Updated Ace3 libraries to r1424-alpha (AceDB-3.0 40 keys Forever characters by first name and surname).
- Minimap icons, Questie and gathering nodes now share one implementation for their icons, texts, opacity and settings, so they behave the same. No change intended in how minimap icons look or work.

# v1.7.0 (9.11.2026)

## New

- **User map pin** pointer shows a name when a TomTom waypoint is at the same place. Some addons copy TomTom waypoints into a map pin, which has no name of its own. This covers, for example, Questie Ctrl+click and BtWQuests quest pins.
- Global **Pointer font** (font, size, outline, color) on the **Appearance** tab. It applies to every pointer text that has no custom font of its own: supertracker, minimap icons, party/raid names and GatherMate2 nodes. Party/raid names keep their own color (class or custom). It is **off** by default, so the game font is used as before.
- **Bypass scanning radius** for every minimap icon type (**Minimap icons → Filter**). Selected types are shown in the whole zone, the same as the existing World Quests option. Vignettes are only reported by the game near the player, so for them it has little effect.
- Option **Show distances as whole numbers** (**General**). Off by default, so distances under 1000 keep their decimal.
- Option **Hide duplicate TomTom pointer** (**Supertracker → General**, shown when TomTom is loaded), **on by default**. Addons such as Questie or BtWQuests often set both a TomTom waypoint and a game map pin for the same place, which showed two pointers. Now only the game's pointer is shown while both are within 10 yards; the TomTom pointer comes back as soon as the game tracks something else. Turn the option off to get the previous behavior.
- Option **Hide icon at the tracked target** (**Minimap icons → Supertracking**), **on by default**. A minimap icon you supertrack (e.g. a flight point) was shown twice: as the icon and as the supertracker pointer. Now only the pointer is shown; the icon comes back as soon as the game tracks something else. Turn the option off to get the previous behavior.
- **GatherLite** support (WoW: Forever): gathering nodes come from GatherLite when GatherMate2 is not loaded. The settings section is now called **GatherMate2 / GatherLite**; node types follow GatherLite's minimap tracking toggles.

## Fix

- **Flightpoints** minimap tracking no longer shows the other faction's flight points, the same as the world map. **Only closest flightpoint** now picks the closest one you can actually use.
- Possible Lua error when another addon removes a TomTom waypoint before any TomTom arrow was shown.
- Lua errors when a pointer category is disabled, when the player position is briefly unavailable, when the game has no details for a map POI, or when TomTom sets a waypoint without a title.
- The minimap icon closest to your heading is now picked correctly around north, and the supertrack keybinding no longer acts on an icon that is gone.
- Copying pointer settings no longer links the colors of the two pointer types.
- Switching, copying or resetting a profile now updates the minimap button and compartment entry, and hides party/raid markers the new profile turns off.
- Crossing a zone no longer shows the HUD when the **Visibility** condition says hide.
- Moving vignettes (e.g. wandering rares) are followed instead of staying at the first position.
- A supertracked map pin without position data no longer follows the mouse cursor on later events.
- The keybinding set in the options is saved and survives logout.
- Disabling World Quest Tracker for a session no longer resets the **World Quests** filter to All.
- Arrival time uses vehicle speed in a vehicle and skyriding speed while gliding.
- Completed quest pointers with a world map texture show the side arrow instead of rotating.
- Pointer textures stay the same after a settings change for waypoints made from minimap icons.
- The game's supertracker icon is only restyled for the target you are actually tracking, and gets its normal look back when **Retexture** is turned off.
- A TomTom waypoint restored at login now uses the configured pointer font instead of the default one.
- Quests whose type was not known yet when first tracked switch to the right pointer type.
- Party members without class info get the party name color, not the raid one.
- Arrival time shows `***` while moving away from the target instead of a time that is never reached.
- Changing **Bypass scanning radius** applies immediately.

## Misc

- Updated libraries: Ace3 (r1403), HereBeDragons (2.18), LibDBIcon-1.0 (57), LibSharedMedia-3.0 (12000005). The unused HereBeDragons-Pins is no longer loaded.
- Less work per update: bursts of quest events are handled once, hidden texts skip their calculations, party/raid markers are sorted only when positions refresh, and only gathering nodes within the scanning radius are kept (previously every node seen during the session, on every map, was processed on every update). Vignettes and world quests that are gone, and quests you no longer track, are removed instead of being kept for the whole session.
- The code is split from one 6000-line file into smaller files by area (settings, compass, one file per marker type, core). No change in behavior.

# v1.6.5a (7.11.2026)

## Fix

- Supertracked available quests (**!** on the world map) now show the quest name, and the pointer uses the quest's real position instead of the mouse cursor position.

# v1.6.5 (6.11.2026)

## Misc
- Bumped TOC (12.1.5, 1.60.1)

# v1.6.4f (25.4.2026)

## Fix

- Speed related error (secret value)

# v1.6.4e (21.1.2026)

## New

- Added an option to the **Minimap icons** filter to only show the closest Flightpoint. You can find this setting in the **Filter** section. It is **off** by default.

## Misc

- Updated TOC to 12.0.0

# v1.6.4d (10.10.2025)

## New

- Added an option on the **General** tab to use **meters instead of yards** (Default: Off). [Suggested by [raptormama](https://github.com/raptormama)]

## Misc

- Updated TOC to 11.2.5

# v1.6.4c (1.9.2025)

## Misc

- **Minimap icons** – Supertracking is now available even if `Texts visibility angle` in the `Texts` pane is set to `0`

## Fix

- Added additional error handling

# v1.6.4b (21.8.2025)

## Fix

- Fixed the pointer not showing for standard user waypoints
- Fixed inconsistent behavior when supertracking minimap icons

# v1.6.4a (19.8.2025)

## Fix

### Minimap icons

I am blind (AGAIN)!

- Added proper Supertracking for minimap icons of vignettes
- Left the options (and code) for user waypoints, although there should be no case where a simple user waypoint is used
- Further code clean-up

# v1.6.4 (17.8.2025)

## Misc

### Minimap icons

- Added support for Dragonriding races
- Keybind now toggles Supertracking instead of only setting it
- Moved Supertracking to its own pane
- Cleaned up the Supertracking code

![MinimapIconsSupertracking](https://i.imgur.com/Baqo58E.png)

# v1.6.3a (15.8.2025)

## Misc

### Minimap icons – Waypoints

Tweaked waypoint behavior. It now attempts to set the supertracker directly to the POI without creating a user waypoint. Only if this fails will it fall back to using a user waypoint. I believe I’ve found a way to do this directly for everything except vignettes.

Apologies for the rapid-fire releases — it seems I need to get back to proper testing before pushing anything live.

# v1.6.3 (15.8.2025)

## New

### Minimap icons – Waypoints

- Added a feature to set the **currently faced minimap icon** as a user waypoint.

**Notes:**
- This works only if `Texts visibility angle` in the `Texts` pane is **NOT** set to `0` (i.e., not showing texts for all icons).
- For **World Quests**, this will *supertrack* the quest directly instead of creating a user waypoint.
  The related options for reward textures and Supertracker retexturing are found under
  `Supertracker` → `WorldQuest` category → `Pointers` pane.

**How to use:**
1. Set a key bind:
   - In the standard WoW UI: `Options` → `Keybindings` → `CompassHUD`
   - Or in the addon UI: `Minimap icons` → `General` pane → `User waypoint` group → `Set as user waypoint`
2. (Optional) Enable using the minimap icon’s texture and retexture Supertracker.

![MinimapIconsWaypoint](https://i.imgur.com/IHKNn7b.png)


# v1.6.2a (12.8.2025)

## Fix

- Fixes `Minimap icons` **Vignettes** positioning.

# v1.6.2 (11.8.2025)

## New

### Minimap icons - World quests

- Added a separate section for World Quest tracking in the `Filter` pane.<br>
You can now choose to:
  - Show **ALL** World Quests in the current zone
  - Show only **TRACKED** quests from the default quest tracker
  - If you have **[World Quest Tracker](https://www.curseforge.com/wow/addons/world-quest-tracker)** installed, show quests tracked in its own tracker
- Added an option for World Quests to  ignore the global `Scanning Radius`.<br>
![MinimapIconsWQ](https://i.imgur.com/pdUp2E1.png)

💭 Possible future improvement<br>
I’m considering adding a layout/customization panel (similar to `Pointers` in the `Supertracker` section) for all icon types — primarily covering, but not limited to:
- Icon position & size
- Custom scanning radius
- Text color

It’s a fair bit of work — but if enough of you would find it useful, I’ll gladly make it happen.<br>
Suggestions are welcome! 😊

# v1.6.1b (10.8.2025)

## Fix
- The previous Minimap icon optimization introduced a memory leak (oops!).</br>
This update should resolve the issue — fingers crossed it sticks this time.


# v1.6.1a (10.8.2025)

## Fix
- Further optimization of the Minimap icons feature.</br>
This change should be more noticeable, especially when traveling between multiple zones.

# v1.6.1 (9.8.2025)

## New

### Minimap icons (New Types)

- Added the following icon types:
  - **Links** – shows shortcuts between maps
  - **Hubs** – major cities
  - **Vignettes** – various visible map events and objects (e.g., active S.C.R.A.P. heaps, world bosses, phase conduits, etc.)

#### Performance Notes

This feature still needs significant optimization.</br>
For now, I’ve implemented some basic conditions that should reduce CPU usage — and hopefully cut the FPS loss by about half.

That said… it still eats FPS for breakfast. 🍳</br>
I’m not a professional programmer, so I don’t yet know the right way to solve it — but I’ll keep trying anyway!

# v1.6.0 (4.8.2025)

## New

### Minimap icons

![MinimapIcons](https://i.imgur.com/NmushPm.png)

**Idea, help, and testing by [readi2play](https://www.curseforge.com/members/readi2play)**

You can now track many of WoW’s standard minimap icons directly on the CompassHUD.

You can configure:
- Tracking radius</br>
- Opacity gradient based on distance</br>
- Icon filtering by type</br>
- Text display options (name, distance, TTA)</br>
- Whether texts are shown for all icons or only the one you're facing

You can enable this feature under the `CompassHUD` -> `Minimap tracking` -> `Minimap icons` on the `General` panel.

#### General setting

This panel lets you adjust the usual basic properties like the vertical position of the icons on the compass, their scale, and how often their visibility should be refreshed.</br>
You can also limit the tracking distance. Setting this to 0 will display all icons from the current zone. (Be warned — that can create quite a bit of clutter!)

Something special: **icon opacity based on distance.**</br>
By default, icons at the edge of the `Scanning radius` (1000 if the radius is 0) will have **minimum opacity**, while those closer to you (around 100 yards — roughly the middle zoom level on the minimap) will have **maximum opacity**.</br>
Icons in between will fade accordingly. If you’d prefer not to use this effect, just set both min and max opacity values to 100%.</br>
![MinimapIconsGeneral](https://i.imgur.com/FvCUD2R.png)

#### Filters

The `Filter` panel allows you to choose which types of minimap icons will appear on your compass.</br>
![MinimapIconsFilter](https://i.imgur.com/hFHQ0SP.png)

#### Texts

As always, you can enable and customize the name, distance, and time-to-arrive (TTA) text.

To reduce visual clutter, there’s an option to show text only for the icon you're currently facing. The `Texts visibility angle` setting defines how far off-center an icon can be and still show its text. Set it to 0 to always show texts for all icons.</br>
There’s also a setting to boost opacity for the faced icon and its text — by default, this is 100%, making it pop out more clearly.
![MinimapIconsTexts](https://i.imgur.com/ssFMMwA.png)

## Misc

### Reorganized options

I hope the default settings of this addon are good enough for most players, but I tend to expose as many configurable options as possible. This often leads to an overwhelming number of settings — and organizing them meaningfully isn’t exactly my strong suit 😅</br>
Still, I’m doing my best to improve that (by splitting them into somewhat "organized" chunks).</br>
![Submenus](https://i.imgur.com/ofaIf0M.png)

In this release:
- All `Pointer` settings have been moved to the new `Supertracker` submenu.</br>
- `Party/Raid` settings are now under `Minimap tracking` together with `GatherMate2` and any future addon integrations ([HandyNotes](https://www.curseforge.com/wow/addons/handynotes) comes to my mind).


I also bumped TOC to 11.2.0

# v1.5.0b (14.7.2025)

## Fix
- Fix for `POI map pin` sometimes using `User map pin` textures

# v1.5.0a (11.7.2025)

## Fix
- Posible fix for In-world SuperTracker texture not always replacing default diamond

## Misc
- Updated libraries

# v1.5.0 (4.7.2025)

## New
- In-world SuperTracker texture replacer
  ![SuperTracker texture](https://i.imgur.com/VlWUldp.png)
  - Lets you replace the default golden diamond of the in-world SuperTracker with a CompassHUD pointer texture.
  - Options to enable this behavior for each type of pointer can be found under `CompassHUD` -> `Pointers` as `Re-texture SuperTracker`. This is enabled by default for World Quests and POIs.
  ![SuperTracker texture options](https://i.imgur.com/brzS5GT.png)


- [GatherMate2](https://www.curseforge.com/wow/addons/gathermate2) integration (disabled by default)
  ![GatherMate2](https://i.imgur.com/kJGB9hg.png)
  - Allows you to display icons for gathering nodes from the GatherMate2 database. These mark potential spawn points — so there’s no guarantee a material will always be present.
  - Only shows nodes that are enabled in your GatherMate2 settings. There’s no need to toggle their visibility on the world map or minimap.
  - Options can be found under `CompassHUD` -> `Addon integrations`. These include `Scanning radius` option, which sets the minimum distance at which a node will appear on the HUD (default is 150). Be aware that setting this too high can clutter your CompassHUD!
    - 100 = max zoomed in minimap
    - 300 = max zoomed out minimap
  ![GatherMate2 Options](https://i.imgur.com/JGXEgbj.png)

# v1.4.7 (18.6.2025)

## Fix
- Removed circular background around `WorldQuests` pointers when not using `Use reward texture` option (thanks [Snagle69](https://legacy.curseforge.com/members/snagle69))

## Misc
- Bumped TOC to 11.1.7

# v1.4.6 (26.4.2025)

## Misc
- Textures used for world quests (when `Use reward texture` is enabled in the `WorldQuests` category under the `Pointers` tab) are now circular with a subtle border to better match the game's visual style.
- Updated TOC to 11.1.5
- *Lua (for programming purposes only):* Cleaned up the code to avoid creating unnecessary global frames. All elements can now be accessed through the main `CompassHUD` frame.

# v1.4.5 (21.4.2025)

## New
- Added a new option (enabled by default) to use map-suggested transitions (such as portals or entrances) when the tracked quest or map pin is located in a different zone. You can toggle this feature using the `Use map transition for pointers` checkbox found on the `General` tab.

  **Tip:** For better results, consider disabling the `Hide pointers to other continents` option (also found on the`General` tab). This setting is now disabled by default for new profiles and fresh installations.

  ![Map transition](https://i.imgur.com/3k87nBR.png)

# 1.4.4 (16.4.2025)

## New
- World quest textures no longer require the [World Quest Tracker](https://www.curseforge.com/wow/addons/world-quest-tracker) addon. The `Use WQT texture` option has been renamed to `Use reward texture` and it can be toggled in the `WorldQuests` category under the `Pointers` tab (enabled by default). The textures used should match or closely resemble those from WQT.

## Fix
- Hide pointers for world map vignettes when you arive at destination
- Nudged pointing arrows (left/right) a bit when not using `Edge rotation`

# 1.4.3 (8.4.2025)

## New
- World map POIs for Taxi locations are now recognized, with proper coordinates, titles, and textures applied.
- World map POIs for Quest offers now display their titles if available (still working on retrieving accurate coordinates).
- World map vignettes (e.g., scrap piles, world bosses, etc.) are now trackable as POIs (configuration in `POI map pin` category on the `Pointers` tab).
- World Quests now support textures from the [World Quest Tracker](https://www.curseforge.com/wow/addons/world-quest-tracker) addon.
If you prefer a unified pointer for all world quests, you can disable the `Use WQT texture` option in the `WorldQuests` category on the `Pointers` tab.

# 1.4.2 (29.3.2025)

## New
- World map POIs (delves, cities, etc.) now have their own preset category, `POI map pin` on the `Pointers` tab. By default, the pointer texture matches the world map texture. If no texture is found, it will fall back to the selected default.

  If you prefer a unified pointer for all POIs, you can disable the `Use worldmap texture` option in the `POI map pin` category.

  ![POI texture](https://i.imgur.com/yef5Ziy.png)

# 1.4.1 (21.3.2025)

## New
- Options to hide pointers to other continents (General tab, default true)

## Misc
- Added category (User Interface) to TOC

# 1.4.0 (6.11.2024)

## New
- Ability to track POI on Worldmap (delves, quest offers, taxis ...)
  - For some map pins (delves, cities ...) I was able to get precise coordinates. If I can't do that, I approximate coordinates from cursor position in the moment of clicking the POI on WorldMap so they may be bit off.

# v1.3.1 (30.10.2024)

## Fix
- Some small fixes for TomTom integration

## Misc
- TOC 11.0.5

# v1.3.0a (4.10.2024)

## Fix
- Fix for world quest pointer stay visible even after world quest is finished

# v1.3.0 (8.9.2024)

## New

### **Markers for group members**
**Idea, help, and testing by [raptormama](https://github.com/raptormama)**

For those who like to quest in a group or for the masochists doing overworld raids and wanting to see every single one of their groupmates displayed as a marker on the compass, we now introduce the brand-new Group Markers feature.

![Heading](https://i.imgur.com/SRvscsO.png)

You can change several options on the `Group tab` in the addon's settings. Primarily, you can decide whether you want to use this feature only in Party or also in Raid (it might get a bit cluttered, so it's off by default), and you can modify the markers.

![Heading](https://i.imgur.com/iEfYw9x.png)

There's also a whole section dedicated to group members' names on `Texts tab` in the `Group` settings. Only the Party section is shown below, but there's also one for Raids.

![Heading](https://i.imgur.com/19hiPvu.png)

We (both [raptormama](https://github.com/raptormama) and I) hope you like it and that there are as few errors as possible.

## Fix

- Fix for TomTom (reported and tested by [yoshimo](https://github.com/yoshimo))

# v1.2.3 (1.9.2024)

## New

- Classic/Modern preset for pointers

## Fix

- Compass visible in Delves

# v1.2.2a (27.8.2024)

## Fix

- Bonus objective tracking and pointer in Modern preset
  - more may come as I will play through the new expansion (sorry for inconvenience)

# v1.2.2 (25.8.2024)

## New

- Option to display heading (idea and testing by [Weischbier](https://github.com/Weischbier))

![Heading](https://i.imgur.com/p5Jcgkl.png)

- Option to show minimap button and/or entry in AddOns Compartment on `General Tab` (request by [raptormama](https://github.com/raptormama))
- Support for DataBroker

## Fix

- Quest pointer did not change scale and orientation (when on the edge) upon quest completion
- Fixed few typos in the settings (there may still be more).

## Misc

- Some shuffling of settings in addon options to make it less crowded and to make more room for additional features.
- "Borrowed" a much more efficient code for obtaining quest positions on the map from [Kaliel's Tracker](https://www.curseforge.com/wow/addons/kaliels-tracker)

# v1.2.1 (21.8.2024)

## New

- More options for scaling (separate width and height)
- Option to show a small indicator when the pointer is out of the HUD boundaries for non-rotating textures
- Option to show/hide center HUD pin indicating player's facing
- CompassHUD gradient background with the ability to change color (see screenshot below)

*Scale and `Out of HUD indicator` settings*

![ScaleSettings](https://i.imgur.com//kxXlfMi.png)

*`Out of HUD indicator` and new `CompassHUD gradient` background demonstration*

![Gradient](https://i.imgur.com/piZGMsG.png)

# v1.2.0a (19.8.2024)

## Fix

- The turn-in pointer texture was rotating at the edge of the compass even when "Edge rotation" was unchecked. This has been resolved.

## Misc

- Revamped the pointer texture presets system to allow for easier addition of new presets.
- Added a new "Classic Turn-In" preset.

# v1.2.0 (18.8.2024)

## New

### **Dynamic Pointer Textures**
**Idea, help, and testing by [sampconrad](https://github.com/sampconrad)**

First of all, the number of pointers has increased. This should somehow accommodate new quest types in the `The War Within` expansion.

On the `Pointers` tab, the settings are now split into two tabs.

The previous options are now moved into a `Texts` tab. The new `Textures` tab now includes settings for more options regarding pointer textures. The `Copy...` functionality will copy only settings from that particular tab.

![PointersTextures](https://i.imgur.com/PjywdZ6.png)

Options are split into two subsections: `Progress pointer`, which will be used when a quest is not finished yet, and `Turn-in pointer`, which will be used when a quest is ready for turn-in (dah!).

Besides the obvious ones, the settings include these two options:

- **Edge Detection** - Previously, the arrows were flipped when on the top side of the compass and, when `Pointers stays on HUD` was checked, they rotated when on the edge of the Compass. Now, for some textures, that may look ridiculous, so you have an option to disable that behavior.
- **Custom Atlas ID** - If you don't like any of the available `Texture` pointers, you can enter an atlasID to use instead. WoW currently doesn't supply the list of these, but you can use, for example, the integrated Texture picker in [WeakAuras](https://www.curseforge.com/wow/addons/weakauras-2) (use `Blizzard Atlas` option) or [TextureAtlasViewer](https://www.curseforge.com/wow/addons/textureatlasviewer).

There are also two `Presets` accessible by clicking that line on top of the pointers list.

![PointersTextures](https://i.imgur.com/SghnLjp.png)

The `Modern` one should closely follow the [The War Within](https://news.blizzard.com/en-us/world-of-warcraft/24117139/user-interface-and-quest-updates-in-the-war-within) new look.


## Fix

- Compass stayed visible in instances

# v1.1.5 (15.8.2024)

## New

- Added `Visibility State` option on Settings tab to set conditions for displaying compass, they use [macro conditionals](https://wowpedia.fandom.com/wiki/Macro_conditionals)

# v1.1.4 (14.8.2024)

## New

- Added an option to include quest text
- Added an option to change the pointers' texture

## Fix

- Fix for 11.0.2

# v1.1.3 (6.8.2024)

## Fix

- Missing new type of quest (ResetByScheduler)

# v1.1.2 (1.8.2024)

## Fix

- The War Within (11.0) Expansion workaround (possible fix by [sampconrad](https://github.com/sampconrad))
- Fix for not finding "portals"
- Bottom edge line vertical positioning is moving the line other way

# v1.1.2-beta (27.7.2024)

## Fix

- The War Within (11.0) Expansion workaround (possible fix by [sampconrad](https://github.com/sampconrad))
- Bottom edge line vertical positioning is moving the line other way

# v1.1.1 (20.5.2023)

## New

- Added option to add edge line (top and/or bottom) for the HUD (settings on the `General` panel)

![EdgeLine](https://i.imgur.com/fjhDr8Y.png)

## Fix

- Strata doesn't work

# v1.1.0 (17.5.2023)

## New

- On the `Pointers` panel you can set visiblity and several other settings for different types of pointers.

![Pointers](https://i.imgur.com/Xh1lwo5.png)

# *v1.1.0-beta1 (16.5.2023)*

## New

- Options for modifying visibility and behavior of quest pointers.

# v1.0.0a (15.5.2023)

## Fix

- Switching profiles generates lots of LUA errors

# v1.0.0 (14.5.2023) - **Initial release**