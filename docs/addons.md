# Other addons

What CompassHUD does together with other addons. Other pages: [the compass](compass.md) · [markers](markers.md) · [back to the ReadMe](../ReadMe.md)

Each addon has its page under `Addons` in the options while it is loaded. Every setting has a tooltip with the details.

**What most of them have in common**

- The markers are off until you turn them on.
- They use the [shared settings](markers.md#shared-settings) for size, radius and texts, until you give them their own.
- They can be read out, and picked with the tracking key (`Track with the key`).

**On this page**: [TomTom](#tomtom) · [Questie](#questie) · [HandyNotes](#handynotes) · [GatherMate2 and GatherLite](#gathermate2-and-gatherlite) · [Routes](#routes) · [Shortest Path Forever](#shortest-path-forever) · [Polestar](#polestar) · [WaypointUI](#waypointui) · [World Quest Tracker](#world-quest-tracker)

## TomTom

- **Crazy arrow**: a pointer to the waypoint TomTom's arrow points at. It is on from the start and goes away when you clear the arrow. With a [route addon](#routes) it leads you there step by step. `Use TomTom's arrow` gives it the arrow of TomTom's minimap theme.
- **Waypoints**: all your waypoints as markers, at any distance and also from other zones of the continent. The tracking key makes the waypoint you face the crazy arrow's target, or clears the arrow when you face that one.
- When the arrow points at what the game is tracking, only the game's pointer shows.

## Questie

![Questie's icons on the compass](images/questie.png)

Shows the icons Questie puts on the minimap: available quests, turn-ins, objectives and townsfolk. Questie's own settings decide which ones. The tracking key tracks the quest itself for turn-ins and objectives of quests in your log.

**The glow doesn't work with Questie?** Questie's `Questie` and `pfQuest` icon themes turn the game's quest areas off. `Questie → Quest areas` can keep them on, but then the game's own quest markers show next to Questie's.

## HandyNotes

Shows the icons HandyNotes plugins put on the minimap, such as MapNotes, treasures and rares, or your own notes. Choose the plugins on its page. `Icons from nearby zones` also shows icons beyond your zone's border. Some plugins give their icons no names. Those icons have the plugin's name.

## GatherMate2 and GatherLite

Shows gathering spots near you, following the addon's own filters. GatherLite is used when GatherMate2 isn't loaded. Unlike other markers, these have their own settings from the start, with a scanning radius of 150 yards.

## Routes

**FarstriderLib** (with FarstriderLib Data) and **Shortest Path Forever** can plan [routes](markers.md#routes) for the tracked target and TomTom's crazy arrow. With both loaded, choose one under `Tracked target → Route & arrival → Route provider`.

- Shortest Path Forever can't plan during combat. The route comes after the fight.
- When your Shortest Path journey goes to the same place, the pointer follows that journey's steps.

## Shortest Path Forever

Besides planning routes, it can show your journey as a pointer above the compass that follows the walking path around the bends. It is off at first and has no texts until you turn them on.

`Look ahead` sets how far along the path it looks. Farther turns earlier and ignores small bends.

## Polestar

![Polestar's arrow on the compass](images/polestar.png)

Everything here is off at first, except `Map pin`.

| Tab | Shows |
|---|---|
| Arrow | the way Polestar's arrow points, drawn as Polestar's own arrow |
| Leg end | a marker at the next stop of the trip, or at the destination on the last leg |
| Destination | a marker at the end of the whole trip |
| Map pin | Polestar's icon on the game's waypoint, when Polestar sets the map pin |
| Minimap icons | the icons Polestar puts on the minimap |

**Arrow**

- The name has the destination and the next stop, for example "Thelsamar" and "Fly to Ironforge". What to kill on the way ("kill ... as you meet them") has a line of its own too, unless long names are set to one line. While more legs follow, the time of the whole trip comes after the arrival time, if Polestar's arrival time is on.
- At a stop, the arrow becomes the icon of how you travel on: a flight, boat or portal.
- It hides when Polestar's arrow hides: on flights, in instances, and while Polestar lets Shortest Path Forever guide you.
- `Hide Polestar's arrow` leaves only the one on the compass. This changes Polestar's own setting, so you find it changed there too.
- Polestar's hints show here too: a target on another floor, what to gather in an area, and staying close to someone you escort.
- `Steadier direction` and `Hide the map pin's pointer` are experimental.

**Leg end and destination** show at any distance, on a ring in Polestar's arrow color. When one of Polestar's minimap icons is at the same place, the leg end takes its look instead of showing two markers.

## WaypointUI

WaypointUI shows your tracked target with its own icon. With this page on, that icon becomes the one CompassHUD puts on the game's waypoint diamond, for every kind of target with `Use this icon on the waypoint diamond` on. At first that is points of interest on the map and world quests, and pins placed with the tracking key.

## World Quest Tracker

Adds a choice under `Minimap icons → Which icons → World quests`: only the quests you track in World Quest Tracker.

## When something stops working after an update

Questie, Polestar and WaypointUI have no public interface for some of the things CompassHUD shows. An update of theirs can turn such a part off until CompassHUD is updated. Please [report it](https://github.com/BelegCufea/CompassHUD/issues).
