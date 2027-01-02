# Adding and changing options

How CompassHUD's options are built, and the rules every option follows. It is for work on CompassHUD
itself; another addon that wants settings for its own markers uses [API.md](API.md#your-own-settings).

- [Checklist](#checklist)
- [Does it need an option?](#does-it-need-an-option)
- [Where it goes](#where-it-goes)
- [A new setting, step by step](#a-new-setting-step-by-step)
- [On/offs and the settings that depend on them](#onoffs-and-the-settings-that-depend-on-them)
- [Experimental options](#experimental-options)
- [Options of other addons](#options-of-other-addons)
- [Marker settings and pointer types](#marker-settings-and-pointer-types)
- [Texts](#texts)
- [Buttons](#buttons)
- [The search](#the-search)
- [Renaming, moving, removing](#renaming-moving-removing)
- [Reference: arg](#reference-arg)
- [Checking](#checking)

## Checklist

For a new setting, all in the same commit:

1. **Default** in `Defaults.lua`.
2. **Option** in the group of its area (`Options.lua`, or the file under `Markers/`).
3. **Place**: a line in the `layout` table of `OptionsLayout.lua`.
4. **Look or not**: sorted in one of the lists in `Looks.lua`.
5. **Depends on something?** It is hidden while it does nothing, and the search still finds it.
6. **Texts** follow the rules below.
7. **Changelog**, and the ReadMe where it describes that area.
8. **Checked**: see [Checking](#checking).

## Does it need an option?

- Not if one value is right for everybody, or if the addon can find out by itself.
- Not for another addon's behavior that the other addon already has a setting for: follow that setting.
- No fixed lists of what a game client has (quest types, maps, ...). Read them from the game, or offer
  everything.
- The default keeps the compass as it was. For a new integration, whether it starts on or off is a
  decision of its own: say what it would change for a player who has both addons.

## Where it goes

Three rules, on every level (pages, tabs, boxes, single settings):

1. **Where a player looks for it**, not where the code is. "Long names" is about all markers, so it is
   a tab of `Marker settings`, although the pointers' code uses it.
2. **What is more general, or changes more, stands above the specific.** Icon presets change every kind of
   target, so they come before the settings of one kind.
3. **Everything about another addon is on that addon's page.** See
   [Options of other addons](#options-of-other-addons).

| The setting is about | Page |
|---|---|
| the whole appearance at once | `Looks` |
| the compass's own frame, letters, heading box, fading | `Appearance` |
| size, position, when the compass shows | `Size & visibility` |
| all markers, or all their texts | `Marker settings` (`Text`, `Long names`, `Size & edges`) |
| the icons that share their settings | `Marker settings → Shared icons` |
| the target the game tracks | `Tracked target` |
| being inside a quest's area | `Quest areas & glow` |
| icons the game puts on the minimap | `Minimap icons` |
| party and raid members | `Party & raid` |
| reading aloud | `Speech` |
| the key and what it places | `Tracking key` |
| one other addon | `Addons → <addon>` |
| the addon itself, performance, debugging | `General` |

`Overview` holds no settings of its own except the addon's on/off: only lines (`feature`) that open a page.
A new page or a big feature with an on/off gets a line there. Other addons never do.

Within a page or box, the same kinds of settings always come in the same order:

- the on/off
- what is shown, or how it behaves
- position (`Vertical adjustment`; of an icon: a positive number is up, above the compass, with
  `VERTICAL_SIDE_DESC` as its description), then size
- texts: `Use custom font`, `Font`, `Size`, `Outline`, `Color`
- `Background` with its color, then `Border` with its thickness and color, then `Rounded corners`
- `Performance` (update rates), then links to related pages (header `Related`), last

If a setting could be on two pages, put it on one and add a link on the other (`linkTo` in
`OptionsLayout.lua`). Never show the same setting twice. The only exceptions are the on/offs on `Overview`,
the speech switches, which are both on `Speech` and on the page of what they read out, and the name rules
(`addNameRules`: which part of a name gets its own line), which are all together in
`Marker settings → Long names` and also on the page of the addon they belong to.

## A new setting, step by step

Example: a toggle `HideInRaid` on `Size & visibility`.

**1. Default** (`Defaults.lua`), with a comment if the values aren't obvious:

```lua
HideInRaid = false,
```

**2. The option**, in the group of its area in `Options.lua`:

```lua
HideInRaid = {
    type = "toggle",
    order = 340,
    name = "Hide in raids",
    desc = "Hide the compass while you are in a raid group.",
},
```

The key is the setting's name in the profile, so it needs no `get` and `set`: the page reads and writes
`Options.<key>` and calls `Addon:UpdateHUDSettings()`. Write your own only for something else (a color, a
value in another table), and call `Addon:UpdateHUDSettings()` in your `set` too.

The option only stores the value. The code that uses it has to read it, with both answers, and notice when it
matters: for this example `shouldShowHUD` (`CompassHUD.lua`), asked again when the group changes.

**3. Its place** (`OptionsLayout.lua`). Its line's place in the table is its place on the page:

```lua
{ header = "When it shows" },
"Visibility", "HideAtNPC", "HideInRaid",
```

`"Group/Name"` takes a setting from another group than the page's `from`. A setting without a line is
missing from the options; with Debug on, `checkOptionsLayout` reports it at login. Groups taken as `whole`
need no line for each setting: there, `order` decides.

**4. Look or not** (`Looks.lua`). A look is what players share and what `Looks` replaces:

| | Look | Not look |
|---|---|---|
| What | texture, color, font, border, background, a marker's ring | what is shown and when, size and position of the compass, filters, behavior, speech |
| Profile setting | `LOOK_SETTINGS` | `OTHER_SETTINGS` |
| Setting of a pointer type | `POINTER_FIELDS` | `OTHER_POINTER_FIELDS` |
| Option of a marker source | `look = true` | nothing to do |

`CompassCustom*` settings are look settings by their name. With Debug on, `checkLookSettings` reports a
setting that is in neither list.

### What our window does with an option

The options are ordinary AceConfig tables, drawn by our own window (`OptionsPage.lua`):

- Supported types: `toggle`, `range`, `select`, `multiselect`, `color`, `input`, `execute`, `keybinding`,
  `header`, `description`, `group`. Anything else (`tristate`, `multiline`, `pattern`, ...) has to be added
  to `OptionsPage.lua` / `OptionsControls.lua` first.
- `width` is not used. A setting whose choices are long gets `arg = { wide = true }`.
- A header or a titled `inline` group becomes a card. Small cards stand side by side.
- `order` counts only in groups taken as `whole`; elsewhere the layout sets it.
- Never let an option depend on its place in the tree (`info[#info - 1]`): pages get moved.
- `hidden`, `disabled`, `get`, `values` and `name` functions are called often, also to try out what another
  setting would show. They must only read.

## On/offs and the settings that depend on them

**What can't be used now is hidden, never greyed out. What is off shows no settings. What has no effect isn't
shown either:** hidden while another setting overrides it, or left out where it can never do anything (the
turn-in icon of a map pin).

There are three ways to do it. Use the first one that fits:

| The on/off is for | Do this |
|---|---|
| a whole page or tab | `switch = "<key>"` on the page or tab in the layout. In a group taken as `whole`: `addPageSwitch(page, key, desc)`, or `arg = { switch = "<key>" }` on the group. |
| a box, or everything under a header | `switch = "<key>"` on the `box` or `header` in the layout, or `arg = { switch = "<key>" }` on the inline group or header. |
| one or a few settings | `disabled` on each of them. |

With the first two, the on/off stands in the title's line and everything else there is hidden while it is
off. You write no `disabled` for that. A text that should show only while it is off gets
`arg = { whileOff = true }`.

For the third one, write `disabled` as usual:

```lua
ShadowSize = {
    type = "range",
    ...
    disabled = function() return not Options.Shadow end,
},
```

`hideUnusableOptions` turns every `disabled` into `hidden`. The page then finds out by itself which switch
hides the setting, and puts it indented under that switch, with "+4 settings" beside the switch while they
are hidden. For that to work:

- The switch (a toggle or a dropdown) is **in the same card and above** what depends on it.
- It is a plain setting of the profile or of a pointer type. A value in another table needs
  `arg = { store = "<table>", storeKey = <key> }`, as the minimap icon filters have (toggles only).
- A setting that should stay beside its switch instead of under it gets `arg = { flat = true }`, and
  `arg.section` to say what it belongs to.
- What belongs to a border or background is hidden while that is "None": `disabled = noTexture("Border")`
  (`Options.lua`). Border and background lists count as switches; fonts and other long lists don't.
- A child can have children. Two levels are enough; with more, make a box or a tab.

If the setting depends on something other than a switch near it, see [The search](#the-search).

When a whole feature is missing in a client (no text to speech, no quest areas), the page shows one short
note instead of being empty: `SpeechUnavailable`, `GlowUnavailable`.

## Experimental options

An experimental option is one that may not work well for everybody, or that relies on something that can
break.

```lua
steady = {
    type = "toggle",
    name = "Steadier direction",
    arg = { warning = true },
    desc = WARNING_COLOR .. "Experimental.|r Smooth out sudden changes in direction by ...",
},
```

- An option of a marker source (`options` of `RegisterMarkerSource`) only needs `experimental = true`: the
  triangle and the start of the tooltip come from that.
- `arg = { warning = true }` puts the warning triangle before its name and colors the name.
- The tooltip starts with "Experimental." in `WARNING_COLOR`, then says what it does and what may go wrong.
- It is **off by default**; a dropdown or slider starts at a value that changes nothing or is known to work.
- The name doesn't say "experimental": the triangle does.
- Settings that only show while it is on need no mark of their own.
- The changelog entry says "experimental" too.
- Once it has proved itself, remove the mark and the word together, and say so in the changelog.

A normal option with a drawback (it can cost frame rate, say) is not experimental: the tooltip says it, or
a line in `WARNING_COLOR` above it. Always use `WARNING_COLOR`; the game's reds are hard to read on the
window's navy.

## Options of other addons

- Everything about another addon is on its page under `Addons`: no mention on general pages, in lists,
  presets or descriptions.
- **An addon that isn't loaded is mentioned nowhere**, not even in the search. Its page is `hidden` while it
  isn't loaded.
- A sentence on one addon's page about a second addon is added only while the second one is loaded.
- Its pointer type goes into `addonPointers` (`Data.lua`), which keeps it out of the presets and copy lists.
  A texture of its own gets `addonPointer`.
- Only these are elsewhere, and only while the addon is loaded: its line in `Speech → What to read out`
  (`addAddonSpeech`), its name rules on the `Long names` tab (`addNameRules`), the choices of `Route provider`, World Quest Tracker's choice in the world quest
  filter, and the ElvUI and EllesmereUI looks.
- A setting that belongs to the other addon is read and written through that addon, and the tooltip says
  that it changes the setting there (`Hide Polestar's arrow`). It has no default of ours and no place in the
  look lists.

An addon that brings markers registers with `CompassHUD.RegisterMarkerSource` ([API.md](API.md)). That makes
its page, on/off, speech and tracking key switches, and marker settings. Its own settings go into `options`,
under a `section` heading if there are several kinds.

## Marker settings and pointer types

**Every marker source** (minimap icons, Questie, ...) uses the settings of `Marker settings → Shared icons`
while its `Use shared marker settings` is on. Otherwise it uses its own settings. A setting they all should have goes into
`markerSettingsArgs` (`Options.lua`) and `markerSourceDefaults` (`Defaults.lua`), and the code reads it with
`markerSetting(source, "<name>")`. If it is worth knowing at a glance, add it to `sharedSettingsSummary`.

**Every pointer type** has its own settings in `Options.Pointers[<type>]`. A new one goes into the pointer
defaults and options built in `ConstructDefaultsAndOptions`, and:

- into `COPIED_POINTER_FIELDS` (for `Copy settings from`), if every type has it;
- on a page outside `Tracked target`, the group with these settings has `arg = { pointer = <type's key> }`.

## Texts

Write for a player who has never seen the code.

**Name**
- Sentence case, short, no period. An on/off in a title's line is `Enabled` or `Show`, or says what it turns
  on (`Show heading`); any other says what it does ("Hide while an NPC window is open"). Never "Enable ...".
- Yards and seconds stand in brackets after the name: `Delay (seconds)`. Degrees and pixels are explained in
  the tooltip, where they aren't obvious.
- Two settings under one title never have the same name, or the search shows the same line twice: "Border
  color" and "Background color", not twice "Color". Where a row repeats (`Any distance`), `arg.section` says
  what each one belongs to.
- The same thing has the same name everywhere:

| Say | Not |
|---|---|
| marker (anything on the compass), icon (its picture) | node, module |
| pointer (the marker of a tracked target) | |
| tracked target | supertracker |
| tracking key | supertrack keybind |
| arrival time | TTA, ETA |
| compass | HUD |
| opacity | transparency, alpha |
| minimap button (ours) | minimap icon (those are markers) |

**Tooltip**
- One to three full sentences, ending with a period. Leave it out if it would only repeat the name.
- What the option does, then what a special value means ("Set to 0 for the whole zone.").
- Another option is named exactly as it is shown; the way to it is written `Marker settings -> Shared icons`,
  with `->`, not `→`.

**Choices of a dropdown** start with a capital letter: `None`, `Top`, `Bottom`, `Top and bottom`. Give a
`sorting` when their order has a meaning.

**Explanations** (`description`) are for what a player must know before touching anything on the page. If it
is about one setting, it is a tooltip.

## Buttons

- The name says what happens: `Reset size`, not `Reset`.
- A button that **replaces several settings** asks first: `confirm = true` and a `confirmText` that says what
  is lost. It doesn't if the player can take it back right there (a look's `Try` has `Revert`).
- The `Profiles` page comes from Ace3 as it is, with its own texts; these rules don't apply there.
- A button that only opens a page is made with `linkTo`.
- A button that every section has, or that only leads somewhere, gets `arg = { noSearch = true }`.

## The search

Names, sections, choices and tooltips are searched. A hidden setting is found too, and the window then leads
the player to the switch in the way. The search knows:

- switches given with `switch`, `Use shared marker settings`, and switches above the setting on its page;
- anything else only if you name it with `arg.needs`: a slider that hides it at 0, or a switch on another
  page.

```lua
arg = { needs = "GlowEaseAfter" }                              -- next to it
arg = { needs = { "QuestAreas", "GlowBox", "GlowEnabled" } }   -- elsewhere, or on a box: its path
```

A hidden setting that no switch would show is left out of the results. That is right for an addon that isn't
loaded, and a mistake for anything else.

The choices of a dropdown whose `values` is a function are searched only with `arg = { findChoices = true }`.
Don't set it on lists of textures: these can name other addons. A tooltip given by a function isn't searched:
what players may look for belongs in the name, or in a tooltip that is plain text.

## Renaming, moving, removing

- **Rename** only the text shown. The key stays as it is: profiles are saved under it. Add the old name to
  `SAME_WORDS` (`OptionsSearch.lua`), and look for it in other tooltips, the ReadMe and API.md.
- **Move** the line in the layout. Then check every `arg.needs`, `linkTo` and tooltip with the old path.
- **Remove**, or change what a value means: convert old profiles in `migrateProfile` (`CompassHUD.lua`). If it
  is a look setting, also raise `LOOK_FORMAT` and add a step to `LOOK_CONVERSIONS` (`Looks.lua`), so looks
  that were shared before still import.

## Reference: arg

| Field | On | Means |
|---|---|---|
| `switch = "<key>"` | page, tab, box, header | that toggle is its on/off, in the title's line |
| `whileOff = true` | description | shown only while the page's on/off is off |
| `beside = "<key>"` | page, tab | a setting on the right of the title's line |
| `warning = true` | setting | experimental: triangle and color on its name |
| `wide = true` | setting | its field fills the line |
| `wide = true` | box | never beside another card |
| `flat = true` | setting | stays beside its switch, not under it |
| `section = "<text>"` | setting | what it belongs to, for the search |
| `needs = "<key>"` or `{ path }` | setting, box (only `{ path }`) | what has to be on (a slider: not 0, a list: not its "none" choice: the one stored as `""`, or its `offChoice`) for it to show |
| `offChoice = "<choice>"` | select | the choice that hides what `needs` this list |
| `shared = "<key>"` | tab | shows its tabs while that toggle is **off** |
| `icons = true` | select | its values are pointer textures (atlas or file): the list shows each one |
| `center = true` | box | its title, texts, pictures and buttons are centered (not its settings) |
| `findChoices = true` | select | the search also reads choices that a function gives |
| `noSearch = true` | setting, button | left out of the search |
| `store`, `storeKey` | setting | its value is in `Options[store][storeKey]` |
| `pointer = "<type>"` | page, tab | its settings are those of that pointer type |
| `firstTab = "<key>"` | page | the tab it opens on, if not the first |
| `chooser = true` | group | a setting on the page chooses the group; no tabs are drawn |
| `opens`, `detail`, `caption` | — | made by `feature` lines in the layout |

## Checking

- `luacheck .` and `luajit -bl <file>`.
- `luajit tools/check_options.lua` from the repo's root (about 20 seconds, no game needed). It loads the
  addon with a stand-in for the game in about 20 sample configurations (with and without the other addons,
  the on/offs at their defaults, all on, all off), and lists what breaks these rules: a setting without a
  place, a default or a place in the look lists, a wrong `arg`, a switch below what it hides, a hidden
  setting the search can't lead to, a mention of an addon that isn't loaded, texts that don't follow the rules. A new `arg` field, or support for another addon,
  has to be added there too. What it can't judge: the right page, a clear text, whether a button should ask,
  how it looks, and whether the setting does anything: it changes no settings and doesn't run the compass.
- In game, with `General → Debug` on, log in: nothing reported about the layout or the looks.
- Open the page, turn every switch in the way off and on, and look at what shows.
- Search for the setting while it is hidden, and follow the steps it gives.
- If it has to do with another addon: once with that addon loaded and once without, then search for the
  addon's name.
- Switch to another profile while the page is open.
