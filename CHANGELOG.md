# Changelog

## 0.28.0 - 2026-12-31

### Changed
- The live window has a minimize button that is always there, in every theme: a minus at the top right, and once minimized a plus in the same place. It replaces the small button left of the session time, which most themes showed only on hover.
- The right-click item is now **Minimize** / **Restore**, and the setting **Minimize the live window**.

## 0.27.0 - 2026-12-28

### Added
- **Farm value leads the live window** in a manual, dungeon or raid run at max level: farm value per hour, its total, and below it the coin and items it is made of. Quest gold counts on the coin side. While leveling, outside a run and in battlegrounds nothing changes, and a pinned stat still wins.
- **Farm value (auction) as the big number**, for Auctionator users: pick it under **Big number** in the right-click menu or the settings.
- **History can measure gold by farm value.** On the gold tab, a button over the chart picks Gold earned, Farm value or Farm value (auction), and the bars, your usual, the rank, Best, the Breakdown and the lists follow. Runs start on farm value and sessions on gold earned; each remembers your choice. Older runs without a farm value are left out and counted, not shown as zero.
- **This run** shows the run's farm value, and the average and best farm value per hour of that place.

### Changed
- In a run at max level, the tooltip's gold card is about farm value and how it compares with your usual run. Gold earned, the net and the value at auction prices follow as separate lines; mail and repairs are in history.
- Shortened amounts of money are cut off instead of rounded, so the live window and history show the same rate the same way: 12g 60s is `12g` in both. The compact view shows one decimal under 10g (`5.9g/hr`).
- Turning off **Show auction value** also hides it as the big number and in history's choices. It is still recorded, and in the export tables.

## 0.26.0 - 2026-12-28

### Added
- **Pause and stop for dungeon and raid runs**, on the run's line of the live window, like a manual run's. While paused, what you earn counts for the session but not the run, and bosses that die are still ticked off. A pause lasts until you resume, also through dying, a trip outside, a `/reload` or a short relog. `/taco run pause` and `/taco run resume` work too. Battleground runs can't be paused.
- **Play inside a dungeon or raid** starts a new run of it after you stopped one. Because it joined midway, it is neither a full clear nor a clear time, but its gold and rates are compared like any other run's.

### Changed
- **The live window and its tooltip show a dungeon or raid run's own numbers** while the run is on, as they do for manual runs: they start from zero when you zone in. The time at the top stays the session's. In battlegrounds the window still shows the session.
- **A run that was ever paused doesn't count toward best and average clear times.** It still counts as a run and as a full clear, and **This run** in history says why there is no comparison.
- **After you stop a dungeon or raid run, it stays stopped** while you are inside, also through dying and running back, a `/reload` or a short relog. Press play, or go out and back in, for a new one. A manual run started inside is no longer replaced after a `/reload` either.
- **Stop run** is in the right-click menu only during a battleground.
- The compact view drops the big number's unit (`14.8k/hr`) when a run's line would leave too little of its name.

## 0.25.1 - 2026-12-28

### Changed
- **The live window shows a manual run's own numbers** while the run is on: rates, honor, reputation, gold, kills, deaths, loot and notable loot start from zero when you press play, and the run's gains and rates stand still while paused. Time to level and to cap go by the run's rate. The time at the top stays the session's, and stopping the run brings the session's numbers back. Dungeon, raid and battleground runs are as before.
- **The tooltip follows**: during a manual run it is titled with the run's name, shows the run's cards with the session's time on a line under the title, and compares the run with your earlier runs of the same name.

## 0.25.0 - 2026-12-28

### Added
- **Play, pause and stop for manual runs** on the live window. Play, left of the session time, starts a run at once, named after the zone you are in. The run's line has pause and stop.
- **Pause a run**: its clock stops, and what you earn until you resume counts for the session but not the run. Also `/taco run pause` and `/taco run resume`.
- **Rename a run** by clicking its name on the live window.

### Changed
- **Start manual run** left the right-click menu: use the play button, or `/taco run <name>`. **Stop run** is in the menu only during a dungeon, raid or battleground run.

### Fixed
- The compact view could freeze the game during a run whose name was too long for the line and ended in an accented or non-Latin letter.

## 0.24.5 - 2026-12-26

### Changed
- **Notable loot sits next to the loot count** at the bottom of the live window, instead of alone at the right edge. A battleground record stays on the right.
- **AFK time reads `6min AFK`** instead of "6m away", everywhere it is shown, and the top of the live window says **AFK** while you are.

## 0.24.4 - 2026-12-25

### Fixed
- **The boss list stays put when you die** in a dungeon or raid: it no longer disappears while you run back as a ghost, and in Blackrock Spire, once something has died in your half of the Spire, it keeps showing that half on the way instead of switching to the other one.

## 0.24.3 - 2026-12-25

### Fixed
- **Gyth** in Blackrock Spire is ticked off together with Warchief Rend Blackhand, with the same time.
- **Bosses the game doesn't announce**, such as Solakar Flamewreath, and rares are ticked off sooner: when they die, where the game says what died, when you or someone in your group has the body targeted, or when you loot it, instead of when you mouse over the body. If the game hides that during the fight, the addon looks again when combat ends.

## 0.24.2 - 2026-12-23

### Changed
- **The addon has its own taco icon**, in the AddOn List, the minimap button and the addon menu, in place of the game's chicken.

### Fixed
- **Delete session** sits in the middle of its button in the Classic and Blizzard themes.
- **Showing** is no longer cut to "Showi...", and **Clear filter** has more room, with the game's own font.

## 0.24.1 - 2026-12-23

### Changed
- **The Showing line says only what is shown.** The session or run you are looking at now comes right after **Showing**, instead of behind "All time". The ways back are buttons at the right end, named after where they go: **Back to session**, **Back to all time**, **Back to 7 days** and so on.

### Fixed
- The note about notable items on the Loot tab is no longer cut short. When it doesn't fit, hover over the tab to read it.

## 0.24.0 - 2026-12-23

### Added
- **This week against the one before.** With Today, 7 days or 30 days picked, **Older** and **Newer** go a day, a week or 30 days back, and the left column says how it compares with the period before it.
- **Places, ranked.** For a period, history lists your dungeons, raids and battlegrounds by what you earned there. Click one to see only its runs.
- **Best** opens the best session or run of what is shown, and hovering over a bar compares it with the one that is open.
- A session's runs end with a line for what you earned **outside the runs**, and a dungeon that wasn't finished says how many bosses died.

### Changed
- **A new layout for history.** The top row always shows the character, the days and what you did. Under it, the **Showing** line names the one thing every number is about: all of that, one session or one run. Click a step of it to go back. The Filter button, the Totals pages and the strip over the chart are gone: totals are what you see on the first step.
- Changing the days or what you did now leaves the open session or run and shows the totals of what you picked.
- **Per hour and Total change every number**, the tabs and lists included. Loot has a rate per hour too.
- Opening a run keeps all your runs in the chart instead of only those of its session. With several places in the chart, each bar has the dashes of its own place's usual.
- **Zones** by XP leaves out sessions that earned none, so time at the level cap no longer pushes a zone down.
- The rate of a period leaves out archived sessions, which don't say which of them earned a stat. Their amounts still count, and the window says so.
- "All your matches" and lifetime jumps are now under All time.
- **History opens on the stat you last looked at**, and keeps it when you pick another character. A session that has only just begun and is still empty is passed over for the one before it.
- **Scroll bars in history can be dragged**, and the mouse wheel moves the chart four bars at a time.
- The parts of a bar in the history chart are easier to tell apart: lighter colors for kills and other experience, honor, and quest and looted gold.
- Buttons that do something (Export, Share to chat) are filled, so they stand apart from switches and menus. "Playing now" and "notable" use the theme's accent color: green now only means better, won or gained.
- Short gold amounts have one decimal up to 9.9g, such as 5.3g/hr.

## 0.23.0 - 2026-12-22

### Changed
- **Gold per hour is gold earned** (looted, vendor and quest gold) everywhere: the live window, compact view and minimap tooltip no longer take spending and mail off the rate. The net is still shown as an amount, and a shared message now calls it "net".
- **One name for each session**, the same in the session picker, history, chart tooltips, shared messages and exports: the places you ran, with Questing or Hunting first when that was most of it. The picker says "Session:" and the start time.
- **Share to chat** in history now shows the message and lets you pick the channel instead of posting at once. Sessions and runs from another day say their date.
- **New session asks first** once a session has 10 minutes of play or a run is active.
- The average in the filter strip is now over only the sessions or runs that earned the stat, like your usual, so the two agree.
- The gold breakdown says **Items (vendor)** and **Items (auction)**.

### Fixed
- The dashed "usual" line in history didn't show its value, and disappeared when it was higher than every bar in view.

## 0.22.1 - 2026-12-22

### Changed
- **This run** in history now starts with the run you selected: its result, length and how that compares with your average, when it started, deaths, and kills in a battleground. The figures for all your runs of that place follow under their own heading, and a battleground says how many of your matches there were won, lost or drawn when that is not all of them.

## 0.22.0 - 2026-12-22

### Added
- **Export your history.** **Export** over the chart, or `/taco export`, opens a box with what History shows, ready to copy: a table of sessions or of runs for Excel or Google Sheets, or a short text for Discord or notes.
- **Results by zone.** The addon now records what you earn in each open-world zone. In history, **Zones** ranks a session's zones by XP per hour, or by farm value per hour on the gold tab, with the time spent in each. With **Filter** open, **Zone totals** does the same for all sessions in the days and characters you picked. Dungeons, raids and battlegrounds stay with their runs, and flights are listed as travel. Sessions from before this update have no zones and say so. Archived sessions keep theirs in the totals.

## 0.21.0 - 2026-12-22

### Added
- **Report a problem** on the settings page, or `/taco bug`: a box with the link to the bug form on GitHub, your addon version filled in, ready to copy.

### Changed
- The chat command for the settings page is now `/taco settings`, matching **Settings** in the right-click menu. `/taco options` still works.
- **Full names.** Characters show with first name and surname everywhere in history. A character you haven't logged in to since this update shows with its first name only. Two characters with the same name also show their class or level.

### Fixed
- Two characters with the same first name could end up in the same saved sessions. Each character now has its own. Sessions that were already mixed can't be separated: they stay with the character that logged in last.
- A character that was listed twice, once with a realm name behind it, becomes one again the next time you log in to it, with all its sessions. This only happens when name and class are the same and one entry follows on from the other in time and level.

## 0.20.0 - 2026-12-21

### Added
- **Filter in history.** **Filter** over the chart picks the days (today, 7 days, 30 days or all time) and a type of run or one place, and shows the totals of what fits: amount, rate per hour, time played and more on the new **Totals** page. Archived sessions count in the totals.
- **All characters** in history's character menu: everyone's sessions in one chart, with their totals. Each session says whose it is and is compared with its own character's usual.

### Changed
- An open history window takes much less work to keep up to date.

### Fixed
- Damaged saved data could cause errors in history: a session with an impossible start time is now dated by when it ended, or shows "No date" without a usable end either, and another character's unreadable session list no longer stops a delete.

## 0.19.0 - 2026-12-21

### Changed
- **A reset dungeon or raid starts a new run**, even if you go back in within 10 minutes. The old run ends at the moment you left, so clearing, resetting and clearing again now gives two runs, each with its own clear time.

### Added
- **Settings page** under Options > AddOns > Taco Sesh Tracker, also opened by `/taco options` or **Settings** in the live window's right-click menu. It adds a choice for the lowest quality listed in notable loot.
- **Key bindings** to open History, show or hide the live window and start a new session. No keys are set to begin with.
- **Addon menu entry** by the minimap: left-click for history, right-click for settings.
- A new player is told once, in chat, how to use the live window.
- **Totals are kept after 200 sessions.** When an older session drops off the list, its totals are kept per day, and its runs still count in the run counts, best times and win rates. The older session itself, its notable loot and its boss kills are not kept.
- **Farm value (auction)**, with Auctionator installed: farm value with looted items at Auctionator's last scanned prices, shown under Farm value in the tooltip and history. An estimate, before the auction house cut. **Show auction value** on the settings page hides the line.

### Fixed
- Damaged saved data in the running session could stop the addon from starting at every login. Unreadable runs, run names and times are now dropped or replaced.

## 0.18.0 - 2026-12-21

### Added
- **Compare a run with the same place.** A run is now compared only with your runs of the same dungeon (and wing), raid or battleground, or manual runs of the same name.
- **This run page** in history: how often you have run that place, your best and average time (wins, losses and match lengths for battlegrounds), and when each boss died. Only full clears and matches you were in from the start count toward times.
- **Name box for manual runs.** **Start manual run** in the live window's right-click menu opens a small box for the name, with your last three manual run names to click.
- **Away time.** While you are marked as away (AFK), the time still counts as played but is left out of every rate per hour, the time to level and the comparison with your usual. The time away is shown beside the time played once it is a minute or more. Older sessions show none.
- `/taco share instance` posts to instance chat, and sharing with no channel now picks the instance group first.

### Changed
- Hiding the live window now tells you how to bring it back.
- `/sesh` still works like `/taco`, but is left alone if another addon already uses it.

## 0.17.0 - 2026-12-18

### Added
- **Battleground results:** won, lost or draw for each match, your win rate in each battleground, and the average honor for a win and for a loss.
- **Deaths**, per session and per run.
- **Repair costs**, listed apart from your other spending. Repairs paid by the guild bank cost you nothing and are not counted.
- **Farm value:** looted coin, quest gold and looted items at vendor price, in total and per hour. It is kept apart from real gold. You can also make it the big number in the live window.

Sessions from before 0.17.0 have no deaths, battleground results or farm value, and say so instead of showing zero.

## Earlier versions

### 0.15 and 0.16
- The Blizzard and Classic themes use the game's own frames, tabs and buttons.

### 0.9 to 0.14
- Themes for the live window, tooltip and history window: Default, Forever, Blizzard, Classic, Alliance, Horde and one for each class.
- **New session** in the live window's right-click menu.

### 0.7 and 0.8
- Resize the live window by its corner, or shrink it to a two-line compact view.
- A shorter boss list that folds away killed bosses and rares.
- Jump counting, with streaks and a lifetime total.

### 0.3 to 0.6
- History rebuilt as a dashboard with tabs, a chart and a session picker.
- Hover panel with one card per stat.
- Boss list with kill times in dungeons and raids.

### 0.1 and 0.2
- First versions: sessions and runs for XP, gold, kills and loot, then honor, reputation and battleground runs, with a live window, history, a minimap button and chat sharing.
