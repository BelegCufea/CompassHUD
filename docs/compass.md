# The compass

How the compass looks, where it sits and when it shows. Other pages: [markers](markers.md) · [other addons](addons.md) · [back to the ReadMe](../ReadMe.md)

Every setting has a tooltip with the details. This page explains what belongs together and what isn't obvious.

## The options window

Open it from the AddOns menu at the minimap, from `Options → AddOns → CompassHUD` in the game menu, or with the minimap button (off at first, `General → Show minimap button`).

![The options window, open on the Overview page](images/options.png)

- **Overview** turns the main features on and off, and all of CompassHUD with the switch in its title.
- **Search** finds a setting by its name, by what it does, and by its name in older versions. When a setting is hidden because something else is off, the window leads you to the switch you need.
- What is turned off hides its settings. If you can't find one, its feature is probably off.
- **Profiles** keeps different setups for different characters.

## Looks

A look changes the frame, letters, fonts, colors and pointer icons. It never changes the size, the position or what the compass shows.

- `Try` shows a look on your compass. `Keep` it, or `Revert` to what you had.
- `Your own look → Restore` brings back the look you had before you first tried another one, even after `Keep`.
- `Export` turns your look into text you can share. `Import` tries a look someone shared.
- `Preview background` puts snow, sand, sky or another background behind the compass, so you see how a look reads there. It isn't saved.

| | |
|---|---|
| **Clean**<br>![Clean](looks/Clean.png) | **Fade**<br>![Fade](looks/Fade.png) |
| **Horizon**<br>![Horizon](looks/Horizon.png) | **Glass**<br>![Glass](looks/Glass.png) |
| **Soft**<br>![Soft](looks/Soft.png) | **Line**<br>![Line](looks/Line.png) |
| **Night**<br>![Night](looks/Night.png) | **Original**<br>![Original](looks/Original.png) |
| **Classic gold**<br>![Classic gold](looks/Classic.png) | **Classic gold, fading**<br>![Classic gold, fading](looks/ClassicFade.png) |
| **Gilded**<br>![Gilded](looks/Gilded.png) | **Forever**<br>![Forever](looks/Forever.png) |
| **Forever, no frame**<br>![Forever, no frame](looks/ForeverFade.png) | **ElvUI** (with ElvUI)<br>![ElvUI](looks/ElvUI.png) |
| **EllesmereUI** (with EllesmereUI)<br>![EllesmereUI](looks/EllesmereUI.png) | **EllesmereUI Soft** (with EllesmereUI)<br>![EllesmereUI Soft](looks/EllesmereUISoft.png) |
| **EllesmereUI Class** (with EllesmereUI)<br>![EllesmereUI Class](looks/EllesmereUIClass.png) | |

The ElvUI and EllesmereUI looks take their font and colors from that addon when you apply them. Try the look again after you change them there.

## Appearance

- **Frame**: background, border, edge line, rounded corners and shadow. Rounded corners always have a plain border in the border color.
- **Directions**: the letters, degree numbers and ticks, the marker in the middle that shows where you are facing, and the **field of view**: how many degrees the compass shows at once, up to all 360.
- **Heading**: your direction as a number. Off at first.
- **Fade**: fades the compass out toward its left and right edge. You choose what fades.

## Size and position

- Drag the compass to move it. `Lock compass` holds it in place.
- In the game's Edit Mode you can move it even when it is locked. Click it there to open `Size & visibility`.
- `Scale` resizes everything. `Width` and `Height` change only the compass, and the markers keep their size. `Size by: Pixels` sets an exact size.
- Marker size is a setting of its own, under `Marker settings → Size & edges`.

![The compass in the game's Edit Mode](images/edit-mode.png)

## When it shows

- `When the compass shows` takes macro conditions. By default it hides only in pet battles. `[petbattle][combat] hide;show` also hides it in combat.
- `Hide while an NPC window is open` hides it at merchants, banks, mailboxes and the like, and while you talk to an NPC.
- In dungeons, raids and other instances where the game doesn't tell addons which way you are facing, the compass is always hidden.
