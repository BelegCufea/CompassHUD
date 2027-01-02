# Markers

Everything the compass can show without another addon. Other pages: [the compass](compass.md) · [other addons](addons.md) · [back to the ReadMe](../ReadMe.md)

Every setting has a tooltip with the details. This page explains what belongs together and what isn't obvious.

## Names, distances and arrival times

Most markers can show a name, a distance and an arrival time. What applies to all of them is under `Marker settings`.

- **Distance** is in yards, or in meters with `Use meters`. For the tracked target it is the game's own distance where the game gives one, the same as at the waypoint in the world.
- **Arrival time** counts in detours: it compares how much closer you got with how far you moved over the last 45 seconds. `Arrival time for a straight path` simply divides the distance by your speed.
- **Long names** show the quest, what to do and the next stop on a line each below the compass, and on one line above it. You can change both on the `Long names` tab, and limit the width. `What gets its own line` has a toggle for each part of a name, such as the next stop or, with Questie, the type of icon; the rest stays on the line before it. `Also split names at` takes your own signs: `- :` splits "Wanted: Ghostmaw" and "Cave - Entrance", and `(` puts "(Innkeeper)" on its own line. A sign counts only next to a space.
- **At the compass's edge**: a pointer whose target is outside the field of view waits at the edge on its side, with a small arrow.

## Tracked target

The pointer to what the game is tracking: a quest, a map pin, a point of interest, a rare, or your corpse while you are a ghost.

- **Icon presets** change the icons of all kinds of targets at once.
- **Pointers** has settings for each kind: normal, campaign, daily and world quests, map pins, your corpse and so on. Each has its own icon and texts, and quests have a second icon for when they are ready to turn in. `Copy settings from` takes them over from another kind.
- **Use this icon on the waypoint diamond** puts the same icon on the game's own waypoint in the world.

### Routes

![The pointer leads to the boat first](images/route.png)

`Route & arrival → Navigation` sets where the pointer leads:

| Choice | The pointer leads to |
|---|---|
| The target itself | the target, straight ahead |
| The game's next exit or portal | the way out of your zone the game suggests, when the target is in another zone |
| A route | the next step of a planned route: a flight master, boat or portal |

A route needs an addon that plans it: [FarstriderLib or Shortest Path Forever](addons.md#routes). The name then says what to do at the next step, for example "Fly to Auberdine", and the distance and arrival time are to that step. The route is planned again when you land, after a loading screen and at the end of each step. Without such an addon, or where it knows no route, the pointer leads to the game's next exit or portal.

### When you're there

Within 5 yards of the target the pointer says `Arrived` instead of the arrival time, and it stops jumping around. You can change the distance and the text, and add a ring or a check mark.

## Quest areas and glow

![The compass glows inside a quest's area](images/glow.png)

The compass glows while you are inside a quest's area, the one highlighted on the map. After 5 seconds the glow dims, so you still know you are in the area.

- The tracked quest and your other watched quests have their own colors. The game only reports areas of quests you are watching.
- Outside the area, the distance is to its edge. Inside, it is to the quest's place, and a small sign in front of the distance marks the change.

## Minimap icons

Off at first. Shows icons of your zone on the compass: cities, events, delves, dungeons, teleports, rares and treasures, flight points, world quests, and the quests in your log.

- **Which icons** picks the kinds. `Any distance` shows a kind regardless of the scanning radius.
- **Look and texts** uses the shared settings, unless you turn `Use shared marker settings` off.

### Shared settings

Minimap icons and the icons of most addons share one set of settings: `Marker settings → Shared icons`. Change the radius, size, opacity or texts there and all of them follow. A kind of icon that should differ gets its own settings when you turn `Use shared marker settings` off on its page.

Two of them explain most questions:

- **Text visibility angle**: only the marker you face shows its texts. Set it to 0 to show them on all markers.
- **Hide marker at the tracked target**: a marker you track is replaced by the tracked target's pointer.

## Party and raid

![Party members on the compass](images/party.png)

Party members show from the start, raid members once you turn them on. Members on another map have a paler marker, and its direction may be wrong. Names can have a background, a border and class colors.

This is for the open world: in dungeons and raids the compass [is hidden](compass.md#when-it-shows).

## Speech

Reads out the name of the marker you face, with the game's text to speech. Off at first.

Each name is read once, after you have faced the marker for a moment. Choose the voice and its volume, what is read out, and whether the distance is read too.

## Tracking key

Sets the marker you face as your tracked target. Press it again while you face the same marker to stop. The key isn't set at first: choose it on the `Tracking key` page.

- It picks the marker closest to the direction you are facing.
- Minimap icons always count. Icons of other addons count when `Track with the key` is on, on that addon's page.
- When the game can't track the marker itself, a map pin is placed there. It keeps the marker's name and icon.
