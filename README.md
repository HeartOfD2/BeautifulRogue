<p align="center"><img src="docs/logo.png" width="220" alt="BeautifulRogue"></p>

<h1 align="center">BeautifulRogue</h1>

<p align="center"><b>Compact Combat Frame with Extras</b> for <b>World of Warcraft: Forever</b>: one frame for every class, plus macro tools and player notes.<br><sub>Formerly EverFrame (and Ultimate EverRogue before that).</sub></p>

<p align="center"><img src="docs/screenshots/in-game.png" width="720" alt="BeautifulRogue in the game: combat frame, sticky notes and a player note"></p>

Health, resource, combo points, range, threat, swing timer, poisons and cooldowns in one movable frame, plus a macro manager with templates that follow your gear, notes and small extras, all in one settings window. Every extra has its own switch.

Works for every class and in every client language: spell and item names are always read from the game. Interface in English and German.

<p align="center"><img src="docs/screenshots/combat-frame.gif" width="560" alt="The combat frame during a fight"></p>

## Features

- **Combat frame:** health and resource with your own text (`{cur} / {max} ({pct}%)` ...) and colors that can change with your health, a five-second-rule line under the mana bar, combo points as bars, circles or diamonds, threat with an optional sound, a global cooldown line and a swing timer for main hand, off hand and ranged. A right-click on the health bar can open your unit menu.
- **Range ruler:** the distance to your target in fine steps, colored by melee, your ranged abilities and the gap between them; in m or yd and only when you want to see it.
- **Cooldown bars:** up to twenty (one by default) with class abilities at their highest learned rank, racials, spellbook finds, your own potions, bandages and trinkets. Icons grey out on cooldown, show charges and can tint by range or missing resource.
- **Layout editor:** order every part by dragging, set height, colors, text, background and edge; hide the frame out of combat, without a target or in a vehicle, and hold ALT, CTRL or SHIFT to bring it back.
- **Macro manager:** general and character macros in groups, a search through 30,550 icons, spell search, a macro assistant, export and import. A right-click moves a macro to the other list and it stays on your action bars.
- **Templates with placeholders:** `{s:1752}` becomes the spell in your language, `{w:W1}` / `{w:W2}` your weapons, `{g:t1}` / `{g:t2}` your trinkets, `{c:name}` a value of your own. When your gear changes, the macros follow: ask, automatically or by hand.
- **Notes:** a notebook with colored groups, notes per player that pop up when you target them, sticky notes on the screen with checkboxes and lists.
- **Rogue module:** nine poison types and sharpening stones with one-click apply (Shift-click takes the next missing one), warnings your way, a blinking Riposte icon, a Slice and Dice timer, and weapon macros you can edit and that keep themselves up to date.
- **Auction House with Pawn:** upgrade percent and percent per gold in every row, with a minimum, sorting and the scale of your choice. Needs Pawn, off by default.
- **Extras:** cursor ring (starts off), damage numbers with your own font, size and duration, fast camera zoom, hide chat, copy chat, sparkling skinnable corpses, and a sound picker with every sound of the game.
- **Look and language:** ten themes for the settings window, your own accent color, fonts with a live preview, English or German whatever language the game runs in.

<p align="center">
<img src="docs/screenshots/layout.png" width="400" alt="Layout editor">
<img src="docs/screenshots/cooldowns.png" width="400" alt="Cooldowns">
<img src="docs/screenshots/macros.png" width="400" alt="Macro manager">
<img src="docs/screenshots/templates.png" width="400" alt="Macro templates">
<img src="docs/screenshots/notes.png" width="400" alt="Sticky notes in the game">
<img src="docs/screenshots/player-notes.png" width="400" alt="Notes on players">
<img src="docs/screenshots/riposte.png" width="400" alt="Riposte icon and its settings">
<img src="docs/screenshots/appearance.png" width="400" alt="Themes, accent, font and language">
</p>

## Installation

Install it with the CurseForge app, or download a release and unpack it into the `Interface/AddOns` folder of your WoW: Forever installation. Keep the folders together: `BeautifulRogue`, `BeautifulRogue_IconData` (the icon list), `BeautifulRogue_Language` (the language choice) and the small `EverFrame` folder that carries the settings of the former name over.

**Coming from EverFrame?** BeautifulRogue takes your settings over on its first start. The package holds a small `EverFrame` folder that only carries them over; you may delete it afterwards. Coming from Ultimate EverRogue: delete the old `UltimateEverRogue` folder, BeautifulRogue starts with fresh settings there.

In game, type `/brogue` to open the settings window (`/ef` and `/everframe` still work); `/brogue help` lists all commands.

## Feedback

Bugs and ideas are welcome as [issues](https://github.com/HeartOfD2/BeautifulRogue/issues). Please add your class, the client language and what `/brogue status` shows.

## Deutsch

**BeautifulRogue** (bis 1.0 EverFrame, davor Ultimate EverRogue) ist eine kompakte Kampfanzeige für **WoW: Forever**: Leben, Ressource, Combo-Punkte, Bedrohung, Reichweite und Cooldowns in einem Rahmen, dazu ein Makro-Manager mit Vorlagen und Platzhaltern, Spielernotizen und Haftnotizen – alles in einem Einstellungsfenster. Das Schurken-Modul bringt neun Giftsorten und Wetzsteine mit einem Klick, ein Riposte-Symbol, einen Zerhäckseln-Timer und Waffen-Makros, die sich selbst aktuell halten. Dazu kommen Pawn-Upgrades im Auktionshaus und kleine Extras, jedes mit eigenem Schalter: Cursor-Ring, Schadenszahlen mit eigener Schrift, schneller Kamerazoom, Chat-Werkzeuge und zehn Themes. Die Oberfläche gibt es auf Deutsch und Englisch; Zauber- und Itemnamen kommen immer aus dem Spiel. Im Spiel öffnet `/brogue` (oder weiter `/ef`) die Einstellungen. Wer von EverFrame kommt, behält seine Einstellungen: BeautifulRogue übernimmt sie beim ersten Start. Wer von Ultimate EverRogue kommt, löscht den alten Ordner `UltimateEverRogue`.

## License

[MIT](LICENSE) © HeartOfD2
