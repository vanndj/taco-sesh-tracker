# Taco Sesh Tracker

A play-session tracker for **World of Warcraft: Forever** (Interface 16001). It shows live XP, gold, honor and reputation rates, kill, death and loot counts and battleground results while you play, and keeps a browsable history of past sessions, dungeon runs and battlegrounds for every character.

## What it tracks

- **XP** by source: kills, quests, other. Time to level from your current XP rate.
- **Gold** by source: loot, vendor, quest rewards, mail, other — minus what you spend — for a net total. Gold per hour is always what you earned (looted, vendor and quest gold), everywhere it shows; the net is shown as an amount, never as a rate. What you pay for repairs is listed apart from other spending; repairs paid by the guild bank cost you nothing and don't count.
- **Farm value**: looted coin, quest gold and looted items at vendor price, in total and per hour. An item counts once, when you loot it, so gold from selling it is left out. Items you buy, get by mail or receive from a quest don't count. Farm value is never added to gold earned or net.
- **Farm value (auction)**, with [Auctionator](https://www.curseforge.com/wow/addons/auctionator) installed: the same, with looted items at Auctionator's last scanned prices instead. An item with no scanned price, or one that can't be auctioned (bind on pickup, quest and account-bound items), counts at vendor price. Each item is priced once, when you loot it, so a later scan doesn't change it. It is an estimate, before the auction house cut, and is never added to gold earned, net or farm value. It can be the live window's big number and what history measures gold by. Sessions and runs that started without Auctionator don't have it. One that started with it keeps counting if you turn Auctionator off, at vendor price. To hide it in both windows, turn off **Show auction value** in the settings; it is still recorded, and in the export tables.
- **Battleground results**: won, lost or a draw for each match, your win rate in each battleground, and the honor a win and a loss pay on average. A match you leave early counts as neither won nor lost.
- **Deaths**, per session and per run.
- **Honor** gained and honor per hour, honorable kills, your own killing blows on enemy players (KB), and the time left until your honor is full. Spending honor never lowers the total, and honor lost because you were already full doesn't count. PvP Rank Points show in the tooltip and history.
- **Reputation** gained or lost with each faction, per hour, and the time to the next standing. Factions under a collapsed header count too. Amounts are never added up across factions, because one turn-in can pay several.
- **Kills** of mobs by you, your group and your pets (from the `PARTY_KILL` event; the combat log is off-limits to addons on the Forever client). A kill only counts when one of you lands the killing blow. The client hides who killed what in battlegrounds, so mob kills there may not count.
- **Loot**: item count, plus a list of notable items (uncommon/green and better).
- **Jumps** from the ground, per session and per run, with your best streak (jumps less than 1.5 seconds apart) and a lifetime total and best streak for each character. Pressing jump while falling, swimming, flying, on a taxi or in a vehicle doesn't count.
- **Zones**: time played, XP, gold earned, farm value, kills and deaths in each open-world zone, to see where leveling or farming pays best.
  - Caves and buildings count for the zone they are in; a city is a zone of its own.
  - Dungeon, raid and battleground runs count for the run, not for a zone. A trip outside is the run's if you come back to it, and the zone's if you don't.
  - Flights are listed as **Travel**, and so is a zone where you spend under a minute of a session without earning anything. On a boat, time counts for the zone the game's map says you are in; out at sea there is none, and that goes under **No known zone**.
  - Zones, runs and the few lines beside them add up to the session. In rare cases loot from a run gets its price after you have left the run for good; it then shows under **Not recorded**. Honor, reputation, loot counts and jumps aren't kept by zone.
- **Time** played. Time spent logged out never counts. While the game marks you as away (AFK), the time still counts as played but is left out of every rate per hour, the time to level and the comparison with your usual; what you earn meanwhile counts. The live window, the tooltips and the history show the AFK time beside the time played, as in `6min AFK`, once it is a minute or more. Sessions from before this was recorded show none.

## Sessions

A session starts automatically when you log in. If you log back in within **30 minutes** of logging out (or `/reload`), the same session continues. After a longer break, the old session is closed at the time you logged out and a new one starts. `/taco new` starts a fresh session any time; inside a dungeon, raid or battleground it also starts a fresh run there, and bosses already killed stay marked. Up to 200 past sessions are kept per character. When an older one drops off the list, its totals are kept per day, and its runs still count in the run counts, best times and win rates. A session you delete is not kept.

Every character has its own sessions, also when two share a first name. A new character made under the name of a deleted one starts with none.

## Runs

- **Dungeons and raids** start a named run automatically when you zone in. If you leave (corpse run, repair trip) and come back within **10 minutes**, the run continues and that time counts toward it. If you don't come back, the run ends at the moment you left. Its line on the live window has **pause** and **stop** (see below).
- **A reset dungeon or raid is a new run**, even inside those 10 minutes. The old run ends at the moment you left, and both can count as full clears. The addon knows of a reset from the game's "... has been reset." message, or, if you didn't get that message (someone else in your group reset it), from a boss dying a second time after you came back. The new run then takes everything since you came back in. If you had also been outside earlier, after that boss first died, the reset may have been then, so neither run counts toward clear times. A death and a run back to the same instance continues the run.
- **Battlegrounds** start a run for each match. The run ends when you leave, and honor or reputation that arrives in the next 5 seconds still goes to it. After a `/reload` or a disconnect of up to 10 minutes, the run continues if you're back in the same match. Arenas don't start runs.
- **Manual runs** cover anything else, like a herb farm. The small **play** button left of the session time starts one at once, named after the zone you are in. **Click the run's name** on the live window to rename it: a box under the window has the name filled in (Enter saves, Escape cancels), with your other recent run names below; click one to use it.

Manual, dungeon and raid runs have two buttons on their line of the live window:

- **Pause** stops the run's clock. Everything you earn until you resume (XP, gold, kills, loot, honor, reputation and the rest) counts for the session, not for the run. The session itself is never paused. A run stays paused until you resume it: through a `/reload` or a short relog, and in a dungeon also through dying, a trip outside or a new session. Bosses that die meanwhile are still ticked off. **A dungeon or raid run that was ever paused doesn't count toward your best and average times**, because its clock isn't how long it took; everything else about it counts. Pausing doesn't change the 10 minutes you have to come back.
- **Stop** ends and saves the run, right away. Inside a dungeon or raid nothing runs after that, not even after a `/reload`, a short relog, or dying and running back, until you press play for a new run of the same place, or go out and back in. Each is a run of its own in the history, with its own gold, loot and time. One you start with play joined midway, so it is neither a full clear nor a clear time; after going out and back in it can be, if the addon can tell that the instance was reset: from the game's message, from a boss of the stopped run dying again, or because you were out for more than 30 minutes. Partial and paused runs do count when gold per hour and the other rates are compared.

The same from chat: `/taco run Mageroyal farm`, `/taco run pause`, `/taco run resume` and `/taco run stop`. Battleground runs have no buttons and can't be paused; **Stop run** in the right-click menu ends one.

While one of these runs is on, paused or not, the live window below the run's line and its bosses counts only the run: the big number and its rate, the time to level or to a cap, honor, reputation, gold, kills, deaths, loot and notable loot. At the start of a run it is empty, and while paused the run's gains and rates stand still. The bars, and the time to a level or cap, still go by your character's real XP, honor and standing, and the time at the top stays the session's. When the run ends, the window shows the session again, the run included. A battleground run doesn't change the window: it keeps showing the session.

### Bosses

Inside a dungeon or raid, the live window lists its bosses under the run's name:

- A **red dot** is a boss you haven't seen die yet. A **green check** is a dead one, with how far into the run it died. A boss the game reports as already dead when you arrive has no time.
- A **silver star** and a "Rare" tag mark bosses that aren't always there. They don't count toward the total.
- The count next to the name (`4/8`) turns green when every boss is dead. Click the name to fold the list away and keep only the count.
- To keep the list short, each wing shows only its live bosses as rows. Dead bosses fold into one **"✓ 3 killed"** line and live rares into one **"★ 7 rares"** line. Click either line to open it to the full rows (dead ones keep their kill times), and again to close it. The choice applies to every wing and is remembered.
- Places with several wings (Scarlet Monastery, Stratholme, Blackrock Spire, Dire Maul) show only your wing as soon as the addon can tell which one it is. In Dire Maul that takes a boss kill.
- If you die, the list stays while you run back as a ghost. Once your wing has a kill, it also stays on that wing until you are back in it or something dies in another.
- Summoned and quest bosses appear once they die. The list starts over when the instance is reset, along with the run (see above).

Rares, and the few bosses the game doesn't announce, are spotted when they die (where the game says what died), by their XP message, by a dead target, focus or mouseover, yours or a group member's target, or by looting them. Inside a dungeon or raid the game can hide this during a fight, so the addon looks again when combat ends. At max level there is no XP message, so if the game hides the death and nobody targets the body and you never point at it or loot it, it stays on the list as alive.

The list belongs to the run. Bosses that died before you joined a normal dungeon, while you were a ghost outside, or before the run started over (`/taco new`, or more than 10 minutes outside) show as alive. Outside English clients, a wing may only be known after a boss kill.

## Windows

- **Live window** — small and movable. One big number leads: XP per hour while leveling (with an XP bar and time to level), gold per hour at max level, farm value per hour in a manual, dungeon or raid run at max level, and honor per hour in a battleground (with a bar to the honor cap). Once a battleground has paid you reputation, honor and reputation per hour lead side by side, each with its own bar. Honor, your most-changed reputation and gold follow underneath once you've earned any, then kills, deaths (once you have died) and loot. During a manual, dungeon or raid run all of these are the run's (see **Runs**). A badge shows the active run, with its pause and stop buttons except in a battleground, and, in a dungeon or raid, its bosses, or whether you won or lost once a battleground is over. While you play battlegrounds the bottom row also counts the matches won and lost. Click to open history, right-click for a menu (with **Settings** near the bottom), hover for the tooltip.
  - **Size grip** — hover the window to see a grip in its bottom-right corner, and drag it right or left to make the window larger or smaller (60% to 150%). The top-left corner stays put unless the window would go off the screen. **Reset size** in the right-click menu goes back to normal. The grip hides while the position is locked.
  - **Compact view** — the small arrow left of the session time (shown on hover), or **Compact view** in the right-click menu, shrinks the window to two lines: the header, then the run's name, boss count and time with the big number's rate per hour beside it, or just the rate outside a run. The play, pause and stop buttons work there too. Click the arrow again, or **Full view**, to get everything back.
  - **New session** in the right-click menu ends the current session and starts a new one, the same as `/taco new`. Once a session has 10 minutes of play, or while a run is active, it asks first, because a closed session can't be reopened. The key binding and `/taco new` ask too.
  - **Farm value in front** — in a manual, dungeon or raid run at max level, paused or not, the farm value per hour leads, with its total beside it. Below it are the coin and the items it is made of, in place of the gold row. Quest gold is on the coin side, which then says **Coin + quests**, so the two make up the total. A run whose loot value wasn't recorded shows gold per hour. While leveling, outside a run and in a battleground nothing changes, and a pinned stat always wins.
  - Amounts of money too long for their place are cut off, never rounded up: 82g 55s is `82g`, on the live window and in history.
  - **Big number** in the right-click menu keeps one stat in front: XP, gold, honor, reputation, farm value or farm value (auction). The last one counts the items in the row below at auction price too. A pin icon shows while it does. A stat with nothing to show (XP at max level, honor or reputation while this session has none, farm value in a session from before 0.17.0, farm value (auction) in one that started without Auctionator or with **Show auction value** off) is greyed out. If the pinned one has nothing to show, the window goes back to **Automatic** until it does.
  - **Theme** in the right-click menu picks the look of the live window, its tooltip and the history window. Each character keeps its own choice. **Default** is the original green board; **Forever** is warm near-black with a bronze frame and gold titles. **Blizzard** puts both windows in the game's own bronze metal frame, with its tabs, dropdowns and red buttons, and bright gold titles. **Classic** is the vanilla look: both windows in the grey dialog border with a title plate on top, character-window tabs, red panel buttons, gold labels and the game's own fonts, even if another addon swaps them. In both, the live window's collapse arrow becomes a plus and minus button that is always visible, and the windows are slightly larger. **Alliance** is deep navy with a silver rim, gold titles and a bright blue accent. **Horde** is red-tinted near-black with a crimson rim, bone-white titles and an ember accent. **Classes**, inside the Theme menu, holds one theme for each class (Druid to Warrior), tinted and accented in the game's own class color.
- **Tooltip** — hover the live window for one card per stat you've earned this session (experience, honor, reputation, gold earned, jumps): the total, the rate per hour and how it compares with your usual, the time to your next level, honor cap or standing, and where it came from. The jumps card adds your best streak this session and your lifetime total and best streak. During a manual, dungeon or raid run the tooltip is about the run: its name is the title, the cards, played time and deaths are the run's, and a line under them keeps the session's time. The run is compared with your earlier runs of the same dungeon (and wing) or raid, or manual runs of the same name, and not at all while there are none. In such a run at max level the gold card is about its farm value: what it is made of, how it compares with your usual run, and then, as quiet lines that are never added to it, its value at auction prices, gold earned and the net.
- **History** — a dashboard of one character's sessions, or of all your characters'. It opens on your newest session, on the stat you last looked at. A session that has only just begun and is still empty is passed over for the one before it.
  - **Top row** — what the window covers: the character (or all of them), the days (today, 7 days, 30 days or all time) and what you did (everything, all dungeons, raids, battlegrounds or manual runs, or one place you have been to). Picking something there shows the totals of all that fits. **Clear filter** goes back to all time and everything, and so does closing the window. A session counts on the day it started, even past midnight. When nothing fits, the window offers wider choices.
  - **Showing** — the line under it names the one thing every number in the window is about, and nothing else: all that the top row covers, such as "All time (30 sessions)", one session, such as "today 20:11, Alterac Valley x3, 1h 34m", or one run, such as "today 21:08, Alterac Valley, 18m, won". Click a session or run, or the arrow beside it, to pick another. **Back to session** and **Back to all time** (or 7 days, today and so on) sit at the right end. **Older** and **Newer** go one session or run at a time; with today, 7 days or 30 days showing they go a day, a week or 30 days back.
  - A session is named after its dungeons, raids and battlegrounds: one place (with how many runs), two places, or their kinds when there are more. When those took less than half the time and you earned XP outside them, it starts with Questing or Hunting. A session without any is Questing or Hunting, with the level you reached.
  - **Tabs** for experience, honor, gold earned, reputation, loot and jumps show the numbers of what the line names. Click one to switch the chart and the lists to it. **Per hour** and **Total** change every number in the window.
  - **Gold earned, Farm value or Farm value (auction)** — on the gold tab, the button over the chart picks what gold is measured by. The tab, the bars, your usual, the rank, Best, the Breakdown and the lists all follow it. Runs start on farm value and sessions on gold earned, and each remembers your last choice. A session or run that didn't record a farm value has no bar and is left out of your usual, the best and the averages; the line over the chart says how many have one, such as "8 of 9 runs have a farm value". Farm value (auction) is offered when something in view recorded it.
  - **Chart** — one bar for each session, or each run, that earned that stat, stacked by source for XP and gold. Click a bar to open it. Turn the mouse wheel or drag the bar underneath for older ones. **Sessions** and **Runs** switch what the bars are; with a session open, Runs opens its first run, and with a run open, Sessions goes back to its session. The dashed line is your usual, with its value beside it: the average of the ones that earned the stat, where longer ones count for more. For a run it covers only runs of the same place: the same dungeon (and wing), raid or battleground, or manual runs of the same name, so with several places in the chart each bar has its own dashes. Anything under 10 minutes, AFK time left out, is faded and doesn't set the scale or take a rank. Hovering over a bar also compares it with the one that is open.
  - **On the left**, the number itself and how it compares: a session or run with your usual, and 7 days, for example, with the 7 days before. The rate of a period is over only the sessions or runs that earned the stat, like your usual, and says how many those were. **Best** opens the best one.
  - **Breakdown**, in the middle, shows where the numbers came from. Hover over a notable item for its tooltip, or shift-click to link it.
  - **Zones**, beside it, ranks the open-world zones of a session or period by XP, or by farm value on the gold tab (at auction prices when that is picked), with the time spent in each. Zones with less than 10 active minutes are listed below the ranking. By XP, only sessions that earned XP count, so time at the level cap doesn't push a zone down. Hover over a zone for everything known about it. It is greyed on the other tabs, and while a type of run or a place is picked, because zones are kept for whole sessions.
  - **This run**, for a run, starts with that run or match: won or lost, or a full clear, how long it took and how that compares with your average, when it started, your deaths, and in a battleground your honorable kills and killing blows. For a dungeon or raid, when each boss died comes next. Below that are all your runs of that place: how often you have run it, and your best and average time (wins, losses and match lengths for a battleground). Only full clears count toward the times: every boss that is always there died during the run (a few often skipped ones aside), none was dead before, the instance wasn't reset and the run was never paused (**This run** then says so); a battleground needs a result for a match you were in from the start. Manual runs have no times. For a manual, dungeon or raid run it also shows the run's farm value, and the average and best farm value per hour of that place.
  - **On the right**, a session or run lists the runs of its session, with a line for what you earned outside them. Click one to open it. A period ranks your dungeons, raids and battlegrounds by the stat on display; click one to see only its runs. A run opened that way has a button to **its whole session**.
  - **All characters**, first in the character menu once you have more than one, puts everyone's sessions in one chart and adds up their totals. Each session says whose it is and is compared with its own character's usual. Reputation stays separate for each faction. Mail between your own characters can't be told from other mail, so it is a figure of its own.
  - **Export**, in the top row, or `/taco export`, opens a box with your history as text, already selected: press Ctrl+C, then paste it elsewhere. It covers everything in the top row, the character (or all of them), the days and what you did, and says so above the text. With History closed that is all time and everything. Switching between the three formats takes your history as it is then; until you do, the text stays as it is.
    - **Sessions** and **Runs** are tables for Excel or Google Sheets, with a header row and a row for each session or run, oldest first: dates, played and AFK time, levels, XP, gold, farm value, kills, deaths, honor, jumps and rates per hour. They are apart because a session's numbers already include its runs. Gold is a decimal number, such as 1.2345 for 1g 23s 45c, always with a point. A figure that wasn't recorded is an empty cell. Archived sessions are one row per day in **Sessions**; their runs aren't kept, so **Runs** leaves them out.
    - **Text** is a short summary with the totals and up to 10 of the latest sessions or runs, short enough for one Discord message.
    - A long table comes in parts. Copy each one and paste it under the last. Fewer days in the top row make it shorter.
    - A name that a spreadsheet would take for a formula gets a `'` in front. The box doesn't open during a fight, and closes if one starts. Reputation, notable items and boss kills aren't exported.
  - Of sessions beyond the last 200 only totals per day are kept: they count in the amounts but have no bars, and are left out of the rates, because it isn't known which of them earned a stat. The window says so. Their runs are only counted, without dates or amounts. A figure that older sessions didn't record says in how many it was.
  - **Gold earned** is looted, vendor and quest gold. Mail, repairs and other spending are listed separately and count in the net. Farm value and Farm value (auction) have their own sections; the one picked over the chart comes first, with its parts.
  - Sessions from before zones were recorded say "Not recorded" under Zones. For a period it says how many sessions it covers.
  - Sessions from before 0.17.0 have no deaths, results or farm value, and say so instead of showing zero. Their spending stays one number, repairs included. With Auctionator installed, sessions without an auction value say that too.
  - **Delete session** removes a closed session (the current one can't be deleted). **Share...** shows you the one-line summary, then posts it where you pick: instance, raid, party, guild or say, whichever you can use right now. The summary names the session, and gives the date when it isn't from today. `/taco share` posts at once.
  - **Names** are shown in full, first name and surname. A character you haven't logged in to since surnames were added shows with its first name only. When two have the same name, their class or level is added. A name that doesn't fit is cut short; hover over it for all of it.
- **Minimap button** — click for history, right-click for the live window, drag to move.
- **Addon menu** (by the minimap) — Taco Sesh Tracker's entry there opens history on a left-click and the settings page on a right-click.

## Settings

The page is under **Options > AddOns > Taco Sesh Tracker**; `/taco settings` opens it too. It has: show the live window, lock its position, compact view, window size (60% to 150%), Big number, show the minimap button, the lowest quality listed in notable loot, whether to show Farm value (auction), and the theme. The theme is saved for each character; everything else is shared by all of them. The page, the right-click menu and the slash commands change the same settings. The game doesn't let an addon open the page during a fight, so asked for then it opens when the fight ends.

## Key bindings

Under **Options > Keybindings > Taco Sesh Tracker**: open or close History, show or hide the live window, start a new session. No keys are set to begin with.

The first time it is installed, the addon says in chat how to use the live window.

## Slash commands

`/sesh` works the same as `/taco`, unless another addon already uses it.

| Command | What it does |
| --- | --- |
| `/taco` | Show or hide history |
| `/taco live` | Show or hide the live window |
| `/taco run <name>` | Start a manual run |
| `/taco run stop` | Stop the active run |
| `/taco run pause` | Pause the run (not in a battleground): what you earn counts for the session only |
| `/taco run resume` | Go on with a paused run |
| `/taco new` | End the current session and start a new one (also **New session** in the right-click menu) |
| `/taco minimap` | Show or hide the minimap button |
| `/taco settings` | Open the settings page |
| `/taco share [channel]` | Post the current session summary (`say`, `party`, `raid`, `instance`, `guild`, `whisper <name>`; default: the instance group, then raid or party, then say) |
| `/taco export` | Copy your history as a table for a spreadsheet, or as a short text |
| `/taco bug` | Show the link for reporting a problem |

## Install

Install **Taco Sesh Tracker** with the CurseForge app, or unzip the download into `World of Warcraft\_forever_\Interface\AddOns\`. The folder must be named `TacoSeshTracker`. Restart the game if it was running.

## Bugs and requests

Open an issue on [GitHub](https://github.com/vanndj/taco-sesh-tracker/issues/new/choose) (you need a free GitHub account), or leave a comment on the Taco Sesh Tracker page on CurseForge.

From the game, type `/taco bug` or use **Report a problem** on the settings page: a box shows the link to the bug form with your addon version filled in. Press Ctrl+C, then paste it into your browser. The link holds nothing else about you. The box doesn't open during a fight, and closes if one starts.

For a bug, say what you were doing and paste any error message. `/console scriptErrors 1`, then `/reload`, turns error messages on. Issues are public, so leave out account names.

## Running the tests

The tests run the addon under Lua 5.1 with a mock WoW API.

```
pip install lupa
python tests/run.py
```

## License

MIT — see [LICENSE](LICENSE).
