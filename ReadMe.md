# CompassHUD

A compass at the top of your screen that shows which way you are facing, and where your quest, your party and the places around you are. And it looks exactly the way you want.

![The compass with a tracked quest, minimap icons and a party member](https://raw.githubusercontent.com/BelegCufea/CompassHUD/master/docs/images/compass.png)

## Your compass, your look

**Seventeen ready-made looks are only the start. The ways to make your own are nearly endless.**

Fonts, colors, borders, backgrounds, letters, ticks, icons, fades, shadows, even the glow: if you can see it, you can change it. Make it a bold golden banner, a thin line you barely notice, or a perfect match for your interface.

![Seven of the ready-made looks, and room for yours](https://raw.githubusercontent.com/BelegCufea/CompassHUD/master/docs/images/looks.png)

- **Try before you keep**: see any look on your own compass with one click, and go back with another.
- **Make it yours**: start from a look you like and change whatever you want.
- **Fits right in**: looks for ElvUI and EllesmereUI take over your interface's own fonts and colors.
- **Show it off**: share your look with friends as text. They paste it, and it's theirs.

## What it shows

- **Your tracked quest, map pin or waypoint**, with its name, distance and arrival time.
- **The way there**: with a route addon, the pointer leads you to the flight master, boat or portal you need next.
- **Quest areas**: the compass glows while you are inside one.
- **Minimap icons**: flight masters, rares, treasures, dungeons, world quests and more.
- **Your party and raid**\*, with names in class colors.
- **Markers from other addons** you use, such as TomTom, Questie or HandyNotes.

It can also read out the marker you face, and track it at the press of a key.

*\* Out in the world, that is. In dungeons and raids the game keeps your direction to itself, so the compass takes a break.*

## Quick start

The compass works right after you install it: track a quest and follow the pointer. To make it yours:

1. **Open the options**: click CompassHUD in the AddOns menu at the minimap, or go to `Options → AddOns → CompassHUD` in the game menu.
2. **Pick a look** on the `Looks` page: `Try` shows it on your compass, then `Keep` or `Revert` it.
3. **Move the compass** by dragging it. `Size & visibility` sets its size and locks it in place.
4. **Turn on what you want to see** on the `Overview` page. Minimap icons and most addon markers are off at first.

## More than 800 settings, one search box

Yes, really: over 800 individual settings, and more than 1,200 with all the supported addons. Nearly endless possibilities have to live somewhere. You could click through all the pages. Or you could **use the search**, at the top left of the options window:

- **Type what you want**, such as `font`, `border` or `opacity`, and click a result to go straight to the setting.
- **No need to know its name**: the search also looks at what a setting does, and knows other words for it. `eta` finds the arrival time.
- **Nothing stays hidden**: when a setting only appears once something else is turned on, the window leads you to that switch.

![The options window, with the search box at the top left](https://raw.githubusercontent.com/BelegCufea/CompassHUD/master/docs/images/options.png)

## Works with your addons

All of these are optional. An addon's settings appear under `Addons` once it is loaded.

| Addon | What you get on the compass |
|---|---|
| TomTom | your waypoints and the crazy arrow |
| Questie | its quest and townsfolk icons |
| HandyNotes | the icons of its plugins |
| GatherMate2, GatherLite | herbs, ore and other gathering spots |
| FarstriderLib | routes to your target |
| Shortest Path Forever | routes, and your journey's walking path |
| Polestar | its arrow, next stop, destination and icons |
| WaypointUI | the same icon on its waypoint as on the compass |
| World Quest Tracker | only the world quests you track there |

## More

- **Guide**: [the compass](https://github.com/BelegCufea/CompassHUD/blob/master/docs/compass.md) · [markers](https://github.com/BelegCufea/CompassHUD/blob/master/docs/markers.md) · [other addons](https://github.com/BelegCufea/CompassHUD/blob/master/docs/addons.md)
- **Problems and ideas**: [open an issue on GitHub](https://github.com/BelegCufea/CompassHUD/issues)
- **Addon authors**: [show your own markers on the compass](https://github.com/BelegCufea/CompassHUD/blob/master/docs/API.md)

## How it's made

CompassHUD is my addon. I started it in 2023 and wrote it by hand up to version 1.6. Since 1.7, most of the code has been written with an AI assistant (Claude). I decide what it does and how it looks, and I play with it every day. If something is broken, that's on me: please [open an issue](https://github.com/BelegCufea/CompassHUD/issues).

Inspired by [Compass](https://www.wowinterface.com/downloads/info14051-Compass.html) and [GoWCompass](https://www.curseforge.com/wow/addons/gowcompass).
