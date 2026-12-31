# CompassHUD

A configurable compass strip that displays your character's heading, along with various markers with information such as name, distance, and time to arrival.

![Example1](https://i.imgur.com/NmushPm.png)


## Inspirations

I was inspired by [Compass](https://www.wowinterface.com/downloads/info14051-Compass.html) and [GoWCompass](https://www.curseforge.com/wow/addons/gowcompass).</br>
While influenced by their ideas, I wrote my own code from scratch—avoiding too much copy-paste.


## Main Features

- Fully movable and resizable compass strip.
- Optional numeric heading display.
- Ready-made looks for the whole compass (try them live, keep or revert), and looks shared as text.
- Support for predefined or custom compass textures, or a strip built from configurable letters and degree marks.
- Plethora of markers to be displayed on the compass:
  - the quest, map pin, POI or vignette you are tracking (supertracking), each quest type with its own look,
  - your corpse while you are a ghost,
  - TomTom's crazy arrow target and all your TomTom waypoints,
  - the next step of your Shortest Path Forever journey (WoW: Forever),
  - where Polestar's arrow points (WoW: Forever),
  - minimap icons (flight points, area POIs, delves, events, dungeon entrances, vignettes, world quests, quests from your quest log, ...),
  - party and raid members,
  - gathering nodes from GatherMate2 (or GatherLite in WoW: Forever),
  - Questie's minimap icons: available quests, turn-ins, objectives, townsfolk (innkeepers, trainers, mailboxes, ...),
  - the icons of HandyNotes plugins (MapNotes, treasures and rares of the expansion plugins, your own notes, ...).
- Routes with FarstriderLib or Shortest Path Forever: the pointer leads to the flight master, dock or portal you need next.
- Name, distance (yards or meters) and time to arrival for markers.
- Profiles for different characters or setups.

### Some examples:

*- Changing background and border:*</br>
![BackgroundBorder](https://i.imgur.com/fKY6J1S.png)

*- Configuring compass HUD FOV (up to 360°):*</br>
![FOV](https://i.imgur.com/Q9HEzRG.png)

*- Allowing quest markers to remain visible on the edge of the compass HUD:*</br>
![QuestOutOfBoundery](https://i.imgur.com/jzSYOS6.png)

*- Customizing visibility, textures, and behavior for various pointer types:*</br>
![CustomTextures](https://i.imgur.com/fhRaRWj.png)

*- Setting numerical heading display options:*</br>
![Heading](https://i.imgur.com/CxlBmpL.png)

*- Questie's icons (quest givers, turn-ins, townsfolk) on the compass:*</br>
![QuestieInAction](https://i.imgur.com/hJeXf5u.png)


## Configuration

Find the `CompassHUD` addon in the `Options` -> `AddOns` section of the game menu. It has the main page and the `Supertracker`, `Tracking` and `Profiles` subpages. The AddOns compartment entry (and the optional minimap button) opens the settings too: left-click in a window you can drag away from the compass, right-click in the game's settings.

Most settings have a tooltip with more details when you hover over them.

### HUD settings

- The `General` tab contains basic global settings:
  - lock the compass in place (it can still be moved in the game's Edit Mode: drag the highlighted compass, click it to open these options), show the minimap button and the AddOns compartment entry,
  - distances in yards or meters, and optionally as whole numbers (distances under 1000 otherwise show one decimal). The pointer for the game's tracked target (quest, map pin, rare, waypoint) shows the game's own distance, the same as its arrow in the world, height included; where the game gives none (and for a target in another zone with `Targets in another zone: The target itself`) it is measured by CompassHUD, as for TomTom's arrow and the minimap icons,
  - the arrival time counts in detours: it compares how much closer you got with how far you moved over the last 45 seconds, so it gets longer on a winding road and stays the same flying straight; standing still keeps the time, and running the wrong way stops counting soon after you turn round. `Arrival time for a straight path` brings back the old time (distance divided by your current speed),
  - update frequency, field of view, scale, width and height (in percent, or in pixels with `Size by: Pixels`), marker scale (all markers, separate from the compass size) and frame strata,
  - `Visibility State`: a macro condition deciding when the HUD is shown (default `[petbattle] hide; show`); the HUD is always hidden in instances where the game gives no player facing (dungeons, raids),
  - `Hide while an NPC window is open`: hides the HUD while an auction house, merchant, bank, mailbox, trainer or other window opened at an NPC or object is open (talking to an NPC counts too); macro conditions can't check for these windows,
  - center the HUD horizontally or reset its position.

![Settings](https://i.imgur.com/wym5Vc0.png)

*The compass in the game's Edit Mode (drag it to move, click it for the options):*</br>
![EditMode](https://i.imgur.com/pf4eOgR.png)

- The `Looks` tab has ready-made looks for the whole compass: frame, letters, fonts, colors and pointer textures, each with a picture. A look never changes the compass size, position or what it shows.
  - `Try` shows a look on the compass right away; then `Keep` it or `Revert` to the look you had, in the same row.
  - Looks: `Clean`, `Fade`, `Horizon`, `Glass`, `Soft` (rounded corners and a soft shadow), `Line`, `Night`, `Classic gold`, `Classic gold, fading`, `Gilded`, `Forever`, `Forever, no frame`, `ElvUI`, `EllesmereUI`, `EllesmereUI Soft` and `EllesmereUI Class` (shown when that addon is loaded, with its font and colors; they match EllesmereUI's themes Clean, Soft and Class: a thin border, rounded corners with a shadow, a border in your class color), and `Original` (CompassHUD's look on a fresh install, also undoes your look changes).
  - `Your own look`: `Restore` brings back the look you had before you first tried one, even after `Keep`. `Export` shows your current look as text to share or keep; `Import` tries a look someone shared. Only the look is shared.
  - `Preview background` puts a plain background (snow, sand, sky, grass, stone, night, ...) behind the compass, to see how a look reads on different surroundings. It is not saved.
  - Tweak a look further in the other tabs.

![Looks](https://i.imgur.com/1GSQnvs.png)

- The `Appearance` tab styles the HUD frame (opacity, border, background, edge line). `Rounded corners` rounds the frame's corners (in pixels, 0 for square); with rounded corners the border is a plain line in the border color, since a border texture's art has square corners. The heading box and the party/raid name plates have their own `Rounded corners`. `Shadow` puts a soft shadow around the compass, with its size and color; it fades toward the edges with the background and border, and the quest-area glow follows rounded corners too. Its `Facing marker` section styles the marker in the middle of the compass, where you are facing: on or off, its shape (the gold tick, an arrow, a triangle, a chevron, a diamond, a short line, or a line through the whole compass), on the top, the bottom or both edges, its color, size, line thickness and how far it sits from the edge. `Fade toward the edges` fades the compass and everything on it out toward the left and right edge: where the fading starts, the opacity before fading and at the edge, how it fades, and which parts fade (background and border, compass, edge lines, minimap tracking, supertracker, party/raid, markers held at the edge). Its `Pointer font` section sets a default font, size, outline and color for all pointer texts. A text with its own custom font enabled keeps using that one. Party/raid names keep their own color setting. `Max title width` sets how wide a line of a name may be on the supertracker pointers and all icon markers (0 = no limit). `Long names below the compass` and `Long names above the compass` set how long names of pointers and markers are shown on each side: `One line` (the default above, where there is often no room for more; the next stop or route step in brackets after the name), `Separate lines` (the default below: the quest, what to do and the next stop on a line each; a line that is too wide is cut off with "...") or `Separate lines, wrap long ones` (it continues on the next line instead; without a max title width, the Polestar pointer wraps like the label of Polestar's own arrow).

- The `Custom HUD` tab lets you choose between the compass texture or a strip built from its parts: main cardinal directions (N, E, S, W), ordinal directions (NE, SE, ...) and degrees, each with its own font, color and position. It also holds the numeric heading display (frame, font, decimal points, north shown as 0 or 360).

![Custom](https://i.imgur.com/ElQIDGp.png)

- The `Speech` tab (accessibility) reads out the name of what is in front of you on the compass, with the game's text to speech: the supertracked target, TomTom's crazy arrow target, where Polestar's arrow leads (read again when it leads to the next stop), minimap icons, Questie icons, gathering nodes, TomTom waypoints and/or HandyNotes icons (the one closest to the direction you are facing), each with its own toggle, optionally with the distance. Each one is read once, when you turn to it and have faced it for a short delay; you can set the facing angle, the delay, the voice (any voice the game offers), rate and volume, and test it. `Only read out names shown on the compass` limits it to what currently shows its name (with a texts visibility angle: the one icon showing its texts). Text to speech is played outside the game's sound channels, so it has its own volume.

![Speech](https://i.imgur.com/GxYMsDN.png)

- The `Glow` tab makes the compass glow while you are inside the area of a quest (the highlighted area on the map), so you see you have arrived without opening the map. It is on by default. The supertracked quest and your other watched quests each have their own color, size, inset (how far the glow also reaches into the compass, fading inward), intensity and pulsing (the others can use the supertracked quest's look). After a number of seconds inside, the glow eases down to a weaker one, so you still know you are in the area. The game only tells whether you are inside the area of a watched (tracked) quest. With Questie, its icon themes `Questie` and `pfQuest` switch the game's quest areas off, so the glow cannot work; `Keep the game's quest areas on with Questie` (shown only with Questie loaded) keeps them on, at the price of the game's own quest markers showing next to Questie's icons. The look of the glow is part of the looks.

### Supertracker

Under the `Supertracker` submenu, you can configure visibility and behavior for the pointers to what you are tracking.

*General behavior settings:*</br>
![PointerGeneral](https://i.imgur.com/qWe8KPX.png)

- `Pointers stay on HUD`: a pointer outside the field of view stays at the edge of the HUD (optionally with an out-of-HUD indicator).
- `Navigation`:
  - `Navigation`: where the pointer leads. `The target itself` points straight at it. `The game's next exit or portal` points, for a target in another zone, at the way out of your zone the game suggests (exit, entrance, portal), with its hint after the name. `A route` (the default) needs a route provider: the pointer leads along the planned route to the start of the next step (the flight master, dock or portal you need), also for a target in your own zone when a flight or a boat is quicker, and the name says what to do there, e.g. "Fly to Auberdine". Distance and arrival time are to that step. Once you are on a flight, boat or zeppelin, or have left the step's start toward its end, the pointer shows the next step; the route is planned again on landing, after a loading screen and at each step's end. Where the provider knows no route, the pointer leads to the game's next exit or portal. Without a route provider, the list offers only the target itself and the game's next exit or portal.
  - `Route provider`: who plans the routes, for this pointer and TomTom's crazy arrow. `FarstriderLib` (the default; with FarstriderLib Data) or `Shortest Path` (Shortest Path Forever, WoW: Forever; its answer comes a moment later, and in combat the route is planned after the fight). While an answer takes more than a second, the pointer's name ends with "(planning route...)". When Shortest Path's own journey goes to the same place (e.g. your tracked quest), the pointer uses that journey's steps, the ones in its tracker, and moves on with them; while Shortest Path is planning its journey, the pointer waits for it instead of planning the same route again. Only installed ones are listed; while the chosen one isn't loaded, the other one is used.
  - `Hide pointers to other continents`.
- `When you're there`: `Show when you're there` (on by default) marks a pointer whose target you have reached, within `Close enough` yards (5 by default) or inside the tracked quest's area. Its arrival time says `Arrived` or `In area` (both texts can be changed; the distance stays; for a quest, close means close to the quest's place), an optional `Effect on the pointer` shows (pulsing ring in a color of your choice, check mark, or none by default), and right at the target the pointer keeps its direction instead of jumping around the compass. It ends half a second after you have left. A quest pointer's distance is to the edge of the quest's area while you are outside it (like the game's own arrow) and to the quest's place in the middle inside it; `Sign before the distance inside a quest area` marks the second one: a drawn sign in the text's color (target by default, ring, crosshair, circle, diamond), a character (`~`, `»`, `·`, `±`, `°`, `@`, `*`), your own `Custom sign`, or none.

*Choosing from pointer texture presets:*</br>
![PointerPresets](https://i.imgur.com/V1mzqaP.png)

There is a pointer type for each kind of target: your corpse (while you are a ghost), user map pin, POI map pin, quest classifications (Quest, Campaign, Important, Legendary, Questline, Meta, Calling, Bonus, Threat, World Quest), daily, weekly and scheduled quests, and an "unknown" fallback. The pointer for TomTom's crazy arrow has the same settings, on the TomTom page under `Tracking` (see Addon integrations).

*For each pointer type, you can also customize:*</br>
*- Visibility, position, size, and textures (separately for a quest in progress and ready to turn in)*</br>
*- Edge detection and rotation (mainly for arrow textures)*</br>
*- Dynamic icon replacements (for World Quests, POI map pins, etc.)*</br>
*- In-game SuperTracker retexturing (the game's diamond above the target uses the pointer's texture)*</br>
*- Copying texture or text settings from another pointer type*</br>

![PointerTexts](https://i.imgur.com/a9x1IA8.png)

*Text display options with font and size selection:*</br>
![PointerTextures](https://i.imgur.com/hUQFmd7.png)

### Tracking

Under the `Tracking` submenu (called `Minimap tracking` before version 2.4.0), you'll find settings for the markers shown along the compass: the icons usually shown on the minimap, party and raid members, and those of other addons (gathering nodes, Questie, TomTom, HandyNotes, Shortest Path, Polestar). These modules can display many icons on the HUD, which costs some performance when everything is enabled.

#### Shared settings

The `Shared settings` section (first under `Tracking`) holds what all icon sections share, in three tabs:
- `Markers` and `Texts`: the settings every icon section uses while its `Use shared marker settings` is on (the default for most of them): scanning radius, update throttle, `Hide marker at the tracked target` (on by default: while a marker is tracked, only its supertracker pointer is shown), position, scale, `Round icons` (on by default: the game's square item, spell and reward icons, e.g. world quest rewards or a HandyNotes rare's loot, are shown round with a ring), an opacity gradient based on distance, and the name, distance and time to arrival.
- `Supertrack keybind`: a keybind that sets the minimap icon or marker you are facing as the game's tracked target (press again to clear it). `What the keybind tracks` lists the other icon sections (gathering nodes, Questie, TomTom, HandyNotes, ...), the same setting as `Use supertracker keybinding` in each section; minimap icons always count while they are shown. For TomTom waypoints it makes the waypoint you face the crazy arrow's target. When the game can't track the icon itself, a map waypoint is set there: it keeps the icon's name, with `Icon texture` its icon, and `Retexture Waypoint` re-textures the game's waypoint diamond; `Round icons` (on by default) shows a square game icon there round with a ring, on the pointer, the diamond and WaypointUI's icon.

#### Minimap icons

The `Minimap icons` section covers standard WoW minimap icons (off by default). It has three tabs:
- `General`: `Use shared marker settings` (on by default); turned off, the icons get their own scanning radius, update throttle, `Hide icon at the tracked target`, position, scale and opacity, starting from the shared ones.
- `Filter`: which icon types are shown, in sub-tabs. Each type has `Any distance` next to it (shown regardless of the scanning radius: everything the game lists for the current map, for flight points this can be the whole continent). `Places`: one row per type. `Quests`: quests from your quest log that have a place on the current map (objective area, or the turn-in when complete), with `Progress` (all, in progress or ready to turn in), optionally only those of the zone you are in, with the supertracker's icons or the game's quest marks. `Flight points` hides the other faction's ones and can show only the closest one. In WoW: Forever it also hides flight points the game still lists but that are not in its world (the Eastern Plaguelands towers, old Riverglades ones). `World quests` can be filtered to none, all, tracked ones or those tracked by World Quest Tracker.
- `Texts` (with `Use shared marker settings` off): name, distance and time to arrival, shown for all icons or only for the one you're facing (`Texts visibility angle`). With an angle set in any icon section (gathering nodes, Questie, TomTom, HandyNotes, ...), only one icon of them all shows its texts: the one closest to the direction you are facing.

*Filter tab, `Places` and `Quests`:*</br>
![MinimapIconsPlaces](https://i.imgur.com/AyYAzuF.png)
![MinimapIconsQuests](https://i.imgur.com/avo0S4y.png)

#### Party/Raid

In the `Party/Raid` section, you can configure the visibility of party and raid members, including icon textures, name display (class colors, fonts, backgrounds), and formatting. On WoW: Forever, the `General` tab sets whether names show with the surname, separately for party (default: full name) and raid (default: first name only).</br>
(Default: Party only)

Members on a different map (another continent, behind a portal, underground, ...) can get their own marker style; their direction may not be accurate.

#### Addon integrations

Each addon has its own section under `Tracking`, shown when the addon is loaded. They all work the same way: off by default; the shared marker settings (scanning radius, update throttle, hide at the tracked target, position, scale, opacity, texts) or, with `Use shared marker settings` off, their own; a texts visibility angle; and optionally the supertrack keybinding and text to speech for the icon you face.

- **GatherMate2 / GatherLite**: possible gathering node locations within a scanning radius. Node types follow GatherMate2's own display filter. In WoW: Forever, `GatherLite` works the same way when GatherMate2 is not loaded, following GatherLite's minimap tracking toggles. Unlike the others, it has its own settings by default.
- **HandyNotes**: the icons HandyNotes plugins place on the minimap: MapNotes, the treasures and rares of the expansion plugins, your own notes, and so on.
  - `Plugins`: which plugins appear on the compass (all by default). Plugins turned off in HandyNotes are not shown either.
  - `Icons from nearby zones` (off by default): also the icons of zones and cities around you within the scanning radius. Off, only the icons of the zone you are in are shown, as on HandyNotes' minimap.
  - Names come from the plugins' own data where they provide it (MapNotes, the expansion plugins of Zarillion and Kemayo, your own notes); other icons are titled with the plugin's name.
  - The supertrack keybinding sets a map waypoint on the icon you face.
- **Polestar** (WoW: Forever): where Polestar's arrow points, as a pointer below the compass, shown like the tracked quest's: along the walking path, to the flight master, dock or portal of the trip under way, then to the guide's goal. The name is the goal and the trip's stop, by default on a line each, e.g. "Thelsamar" and "Fly to Ironforge" under it, or on one line as "Thelsamar (Fly to Ironforge)" (`Appearance → Pointer font → Long names below the compass`); distance and arrival time are Polestar's (along the walking path). While the trip has more legs, the arrival time is followed by the whole trip's time as Polestar's arrow shows it, e.g. "0:45 (total 6:30)", when Polestar's own arrival time is on (Polestar settings). Polestar's arrival counts as "you're there". At a stop where the next leg starts (the flight master, dock, portal, or where to hearth), the pointer shows that leg's icon instead of the arrow, as Polestar's arrow does (`Textures → Travel icons at stops`, on by default). The pointer hides when Polestar's arrow does: on a flight, in an instance, on another continent, and while Polestar lets Shortest Path Forever guide (its hand-off, or a Shortest Path journey you started, e.g. with Shortest Path's `Route to the focused quest`), and while you hide Polestar (its minimap button, the addon compartment, `/polestar hide`), also with Polestar's "Keep the arrow when hidden"; Polestar's minimap icons and leg end hide with it too. The pointer's settings are on the `Arrow` tab of `Tracking → Polestar` (next to `Leg end` and `Minimap icons`, see below), with its own tabs: `General` (`Enabled`, off by default; `Hide Polestar's arrow`, see below; `Use text to speech`, the same setting as `Polestar's arrow` on the `Speech` tab), `Textures` (by default `Polestar's arrow`: Polestar's own arrow, drawn by Polestar itself, so it looks just like its arrow: its colors, turning to its near color as you get close, its arrival ring, the leg's icon at a stop. It points where the target is and turns as smoothly as Polestar's arrow, at Polestar's own turn setting (`Free rotation`, on by default; off, it points at the compass like the other pointers and turns sideways at the edge with `Edge rotation`). `Arrow style`: as Polestar's arrow (the default), or 3D, Flat, Halo dart or Hearth dart for the pointer alone. Any other pointer texture can be picked too) and `Texts` (with `Text background`, a small background behind each text line, by default fading in only while one of the lines overlaps another text on the compass, such as the tracked quest's pointer, a marker's texts or a party member's name (`Only over other texts`): by default `Soft veil`, the soft-edged shade of Polestar's windows, or `Plate`, the plate Polestar can put behind its own arrow's text, both in `Color` (by default the dark navy of Polestar's windows at 80%, with its own opacity), or `None`). The pointer is drawn over the tracked quest's pointer, so where both sit below the compass, its arrow and its texts on their background stay on top. `Hide Polestar's arrow` hides Polestar's own arrow while the pointer shows the way: it is Polestar's setting `Let a following addon show the way` (Polestar settings: Guide, Arrow & routes), so changing it in one place changes it in the other. `Hide the map pin pointer of Polestar's pin` (experimental, off by default): when Polestar sets the game's map pin (its `Blizzard waypoint` setting, or its ground trail's pin), the Map Pin pointer is hidden, as the Polestar pointer already shows the same way; map pins you set yourself keep their pointer. With WaypointUI, the pin is also recognized by the Polestar mark WaypointUI keeps on it. Otherwise, after a reload, the pin counts as Polestar's when it lies right at Polestar's destination or at the end of the leg under way. `Steadier direction` (experimental, off by default): Polestar's arrow aims at single points ahead on the path and sways when that point jumps, sometimes even on a straight road; with this on, the pointer points where Polestar's walking path leads over the next yards (`Look ahead`, 40 yards by default: farther turns earlier into bends and ignores more small wiggles; before a sharp turn it points at the corner), as the Shortest Path pointer does. Where there is no path to follow (far off it, a flight master or portal ahead), small wobbles of Polestar's direction are smoothed out instead. Polestar's own arrow is not changed. `Polestar's hints` (on the `General` tab, each on by default) show more of what Polestar's arrow shows: `Floor hint`, an arrow up or down in front of the distance when the target is on another floor; `Gathering areas`, inside the area where the guide's step has you mine, gather herbs, skin or fish, the profession's icon on the pointer and Polestar's line about what to do there (e.g. "Roam Red Cloud Mesa for Copper Ore") in place of the arrival time; `Escorts`, while the character you escort is in sight, Polestar's escort icon and "Stay with her" (or him) in place of the arrival time, with the pointer no longer turning, as the game doesn't tell where that character is. Text to speech reads the gathering area's or escort's line once when it comes. Parts of this read Polestar's internals, so a Polestar update may make the pointer aim straight at the goal until CompassHUD is updated.
- **Polestar icons** (WoW: Forever, `Tracking → Polestar`): three marker modules, each with its own `Enabled` (off by default).
  - `Minimap icons`: the icons Polestar places on the minimap, in Polestar's own look: quest objectives, hand-ins and available quests, rares and treasures, flight masters, docks, inns and services, spawn spots, upcoming steps, and others such as your corpse. Which icons appear is decided by Polestar's own settings: exactly those it shows on the minimap.
  - `Leg end`: where Polestar's arrow leads: the flight master, dock or portal where the travel leg under way ends, else the guide's goal. Shown at any distance, also while Polestar's own minimap pins are off. When Polestar shows one of its minimap icons there (the flight master, the dock, ...), the leg end takes it over: that icon, a little larger, on a ring in Polestar's arrow color, instead of two markers in one place. At a stop without such an icon it shows Polestar's icon for how the trip goes on from there (a flight, a boat, a portal, ...), and at the goal Polestar's target mark. Settings: `Take over the icon at its place` (on), `Take over icons within` (20 yards), `Size` (130%, relative to the other icons), `Ring` (on) and `Stay on HUD` (on: when the leg end is outside the compass, it stays at the compass's edge on its side, like the pointers with `Pointers stay on HUD`, with the out-of-HUD indicator when `Supertracker → Pointer Out-of-HUD indicator` is on). It has no scanning radius: it fades with the distance instead. It uses CompassHUD's shared marker settings (`Tracking → Shared settings`); turn off `Use shared marker settings` to give it its own position, size, opacity and texts.
  - `Destination`: Polestar's target pin, the goal of the whole trip, also while the trip first goes by flight master, boat or portal. Shown at any distance, in Polestar's look, on a ring in its color. On the last leg it is the same place as the leg end: then only the leg end is shown, while it is on. Settings: `Size` (130%), `Ring` (on) and `Stay on HUD` (on), as for the leg end; no scanning radius either.

  As with the other marker modules, the texts show only on the marker you face. Polestar has no public interface for its map pins, so a Polestar update may turn these off until CompassHUD is updated.
- **Questie** (experimental): the icons Questie places on the minimap: available quests, quest turn-ins, quest objectives and the townsfolk chosen in Questie's minimap menu. Which icons appear is decided by Questie's own settings. The name can show the kind of icon in parentheses, e.g. "Innkeeper Farley (Innkeeper)". The supertrack keybinding tracks the quest itself for turn-ins and objectives, else it sets a waypoint with the icon's name and look. Questie has no public interface for its icons, so a Questie update may turn this off until CompassHUD is updated.
- **Shortest Path Forever** (WoW: Forever): your journey as a pointer above the compass that follows the walking path (the dotted line on Shortest Path's maps) bend by bend, like its direction arrow: it points where the path leads over the next yards, turning into a bend before you reach it and ignoring small wiggles. Before a sharp turn or a switchback it points at the corner, not across it. It has no icons of its own, just the pointer, so its tabs are those of the supertracker's pointer types: `General` (`Enabled`, off by default; `Look ahead`, 40 yards by default: how far along the path the pointer looks, farther turns earlier and smoother, nearer follows the path more closely, 0 points at the next bend), `Textures` (one pointer texture, a journey has no turn-in; by default `Shortest Path pin`, the gold pin of Shortest Path's own compass, 150% above the compass at 120% size. The pin turns toward the way at the compass edge with `Edge rotation`, and with `Point toward the compass`, on by default, it points down above the compass and up below it. While Shortest Path is loaded, the pin is in the texture list of every pointer type) and `Texts`. The texts are off by default; turned on, the name is the journey's destination with the step under way in parentheses, e.g. "Auberdine (Fly to Auberdine)", and distance and arrival time are along the path to the end of the walk (the flight master, dock or destination).
- **TomTom**: your TomTom waypoints, and the crazy arrow's target as a pointer.
  - Waypoints are shown with the icon of TomTom's minimap theme. `Waypoints from other zones` (on by default) also shows those set on other maps of the continent you are on, e.g. in the zone around a city. `Any distance` (on by default) shows them beyond the scanning radius, fading to the minimum opacity. The crazy arrow's waypoint is not shown twice.
  - The supertrack keybinding makes the waypoint you face the crazy arrow's target. Pressed while facing the crazy arrow's waypoint, it clears the arrow (the waypoint stays in TomTom).
  - `Crazy arrow` tab: the arrow's pointer, with the same settings as the supertracker's pointer types (textures, texts, position). `Lead the way with a route` (on by default, needs a route provider) leads the pointer along a route to the waypoint, as `Navigation: A route` does for the game's target, planned by the `Route provider` under Supertracker; off, or without a provider, it points straight at the waypoint like TomTom's arrow. `Hide duplicate TomTom pointer` (on by default) shows only the game's pointer when the arrow's waypoint is at the same place as what the game is tracking. `Use text to speech` reads out the arrow's waypoint. `Use TomTom's arrow` (off by default) uses the arrow of TomTom's minimap theme instead of the pointer textures; it points at the compass, and sideways toward the waypoint when the pointer stays at the compass edge. The pointer follows TomTom's arrow: it goes away when the arrow is cleared, and hides while TomTom hides it (e.g. when the waypoint is on another continent).
- **WaypointUI**: its icon for your tracked target (the marker in the world, the label above it and the arrow at the screen edge) shows the pointer's texture, for each pointer type with `Re-texture SuperTracker` on (`Supertracker → Pointers → the pointer type → Textures`), just as the game's diamond does without WaypointUI. Its section has only `Enable` (on by default; by default only the POI map pin and World Quest pointers and the supertrack keybinding's waypoints have `Re-texture SuperTracker` on). WaypointUI keeps its frame around the icon. A world quest's reward icon (`Use reward texture`) is shown round with a ring, as on the compass. Its frames are not a public interface, so a WaypointUI update may turn this off until CompassHUD is updated.
  - A map pin Polestar set (Polestar's `Blizzard waypoint`, also when WaypointUI sets it for Polestar) gets Polestar's look instead, on the game's diamond too: `Re-texture SuperTracker` on the Polestar pointer (`Tracking → Polestar → Arrow → Textures`, on by default). At Polestar's destination its target icon in the arrow color; at a stop of the route (flight master, dock, portal, ...) the icon of how you travel on (`Travel icons at stops`) in Polestar's arrival color (`Arrival color at stops`), both colors from Polestar's settings. `Color WaypointUI's whole waypoint` (on by default) puts the color on all of WaypointUI's waypoint (the beam, its texts, the label's arrow, the arrow at the screen edge while it points at the destination), not only the icon. The look follows the route live, also for a pin already shown.
- **FarstriderLib** (with FarstriderLib Data): a route provider for the supertracker pointer and TomTom's crazy arrow pointer (see `Navigation` and `Route provider` under Supertracker and the TomTom `Crazy arrow` tab). It adds no section of its own.
- **World Quest Tracker**: its tracked quests can be used as the world quest filter for minimap icons.

*Questie icons on the compass, and their settings:*</br>
![QuestieInAction](https://i.imgur.com/hJeXf5u.png)
![QuestieSettings](https://i.imgur.com/qHnkZhv.png)

### Miscellaneous

#### Custom compass strip textures
You can use your own.<br>
It must be 2048x16, have 720 degrees starting from N(orth), and be in BLP or TGA format (see `CompassHUD.tga` in the Media folder for reference).

Save your file somewhere in the `Interface\Addons` folder (outside any addon folder to avoid deletion on update).

In your SavedVariables file located at `WTF\Account\<AccountID>\SavedVariables\CompassHUD.lua`, add:</br>
*`CompassTextureTexture = [[Interface\Addons\]] .. {your file name without extension}`*</br>
just after the line containing:</br>
*`["PositionX"]`*

Check that you put it in the correct profile. Edit the file only while the game is closed (or logged out), as the game overwrites it on logout.


## For addon authors

Your addon can show its own markers on the compass (with names, distances, the supertrack keybinding, text to speech and a settings page of their own) through CompassHUD's interface: see [docs/API.md](https://github.com/BelegCufea/CompassHUD/blob/master/docs/API.md), with a complete example addon.

## Issues and suggestions

If you run into problems or have feature requests, feel free to [open an issue on GitHub](https://github.com/BelegCufea/CompassHUD/issues).
