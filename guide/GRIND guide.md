# GRIND guide

*Gamified Real-work Interface for Nerdy Devs.* Pick a page on the left. Everything here is optional: GRIND works if you only ever look at **Home**.

**New here? Do these three things first:**
1. Open a **new** Claude Code tab and send it a message.
2. Watch it fight on [Battles](grind:battles).
3. When it's done, look at [Home](grind:home): it says which tab needs you.

**Nothing moves on Battles?**
- Connected Claude yet? [Settings](grind:settings) › Files & tools › **Run the setup again**, third page: **Connect Claude**, or **Connect again**.
- Tabs that were open before you connected don't count. Open a new one.
- Still nothing: Files & tools › **Check my setup** says what's missing.

Tips show up in the corner while you explore. Turn them on or off in [Settings](grind:settings), under Files & tools.

## Home: who needs you
[Open Home](grind:home)

- **Needs you** lists the tabs waiting for a reply. Click one to see its last message.
- **"Need you" and "resting" are different.** Red means the chat asked you something and can't go on. Resting means it finished, and you can answer whenever you like.
- **An orange line** means a reply there will be expensive: the chat has been quiet for over an hour, so all of it has to be sent again. A new chat is often cheaper.
- **MP** is your 5-hour limit, **WK** your weekly one. "As of 20m ago" means no tab has reported since then, so the real number may be lower.
- Drag a panel by its title to move it, or by its edge to resize it. The **Layout** button at the top has **Tidy up**, **Undo** and the rest.

## Battles: your tabs at work
[Open Battles](grind:battles)

- One room per tab. Reading is a bow shot, an edit is a sword swing, a test is a healing spell, a shell command is magic, and an error is a hit you take.
- **HP** is how much room the chat has left. Start a new chat before it runs out.
- When a fight ends, its report says what it cost. **Click the report to watch the fight again.**
- Click a hero or a monster for a close-up.
- A crew has one room of its own, named "Crew:".
- **Layout › Free** lets you move and resize rooms. Drop a room on another and they trade places. **Reset** puts them all back in equal rows.

## Radar: all your tabs on one map
[Open Radar](grind:map)

- Every tab is a place. Click one to see its next step and its last battle.

## 2D, 3D and the town
[Open Settings](grind:settings)

- Settings › Performance has **Battle style** and **Town style**. They are separate: 2D battles with a 3D town works fine.
- **The 2D town** is a page of shortcuts: Guild hall, Workshop, Collection, battles, and the chats that need you.
- **The 3D town** is a square you walk through.
- The **Town** button is on Battles and in the Guild. **Esc** leaves.
- **Feels slow or the fan gets loud?** Pick **Eco** in the same place, or go back to 2D. 3D uses more memory and graphics power.

## Usage: will it last?
[Open Usage](grind:usage)

- **Real numbers:** HP, MP and WK come from Claude Code itself, through its status line. A status line of your own keeps working, and GRIND reads the numbers on the way to it. If they stay empty, the README's "Usage numbers" says what to do.
- **Estimates:** the forecast line, MP per battle, "about N%" on a crew and the cost of a cold chat are worked out from your own past numbers. They can be off, most of all in the first days.
- **What it can't see:** use on claude.ai or your phone shows up only after a tab on this PC reports again.

- The graph shows where your MP is heading before it refills.
- **Do this** is one suggestion, picked from your limits and your quests.
- **What it went to** shows tokens per quest and hours per project.
- **Reset credits:** write down the ones you have, and GRIND says when to use them.

## Board: your quests
[Open Board](grind:board)

- This is your own quest list. Type a quest at the top, press **Start** when you begin and **Done** when it's finished.
- Finished quests give EXP and loot: Small 50, Medium 100, Big 250, Epic 500 EXP.

## Guild: loot and levels
[Open Guild](grind:party)

- **Your level** comes from finished quests only. Fights don't raise it.
- **Your heroes** level up from fights: a read gives 1 EXP, an edit 2, passed tests 3, a helper coming back 10. An error costs nothing.
- **Tools** (Bash, Edit and so on) level up each time they're used.
- **Loot** is decided when a quest is finished: one roll, two from 250 EXP, three from 500. Removing an open quest gives nothing.
- **Relaxed, Normal and Grindy** (Settings › Pages) change how much EXP a level needs and how often good loot drops. Loot you already have never changes.
- **Rebirth** opens at level 50, and you never have to use it. Your level starts over with a star, a title and 5% more EXP per star. Total EXP, loot and dice stay, and you can take it back the same day.

- **Party:** your heroes. Any hero can take any job.
- **Workshop › Quick Craft:** press **Surprise me** or **Make 5**. You see the dice and the price first, and nothing is spent until you press **Craft and reveal**. **New ones first** picks dice you've never had.
- **Recycle spare molds:** melts d4 and d6 molds you don't need into 1 resin each. Three of each size always stay (that's what fusing needs), and so do molds you protected. You see the new resin and what's left first, and nothing melts until you press **Recycle them**.
- **Custom Craft** is the full Forge: pick the mold and the colour, fuse molds, use your own skins.
- **Open loot** shows what your finished quests dropped, like a card pack. It's on your shelf already, so skipping it loses nothing.
- **Loot Shelf:** click anything to protect it from Quick Craft, recycling and treats, or to see only the recipes that use it. Click a heading to fold it.
- **Alchemy and Kitchen:** what you can make now comes first. Scroll over the list for more.
- **Practice mode** (beside the tabs): plenty of everything, and nothing is spent or saved.
- **Collection:** the binder has a pocket for every size and colour. Click a die to mark it as a favorite, or an empty pocket to set that die up. Below it: your dice, a table to roll them on, and every monster you've beaten.

## Crew: several agents on one job
[Open Comms](grind:tavern)

1. Comms › Crew. Type what you want and press **Plan it**.
2. Read the plan and press **Start**.
3. When it's finished, press **Copy for a chat** and paste it into the Claude tab that needs it.

- **Every agent is a full Claude chat.** A Medium crew on a hard question can use 5 to 10% of a Pro plan's MP. Start with Small.
- The **Model** button picks who does the work. Thrifty is the cheapest mix.
- Builders work on a copy of your project. Nothing comes in until you press **Bring it in**.
- A crew stops by itself at your MP reserve (10% unless you change it under Settings › Limits), and keeps what it has found so far. Agents that are already working finish their step, so it can end a little below that.
- Its agents can't run commands. The one exception is a **test command** you type in yourself: GRIND runs that on the copy, with your own rights.
- **ChatGPT checks too** sends what it checks to ChatGPT, and uses that allowance.

## To review: notes and pictures
[Open Comms](grind:tavern)

- Files your tabs mention land here, grouped by tab. Press **Read** and they open inside GRIND.
- **Set aside** folds up a tab you're not working on. Its files wait at the bottom until you bring them back.
- Test lists get **Works**, **Not right** and **Confusing** buttons. **Copy my answers** gives you one line to paste into that chat.
- **Find any note in a tab's folder…** searches a tab's whole folder.
- At the end of a note, every file it names has its own buttons.

## Comms: talk to your AIs
[Open Comms](grind:tavern)

- **Right now:** one line per tab, sorted by whose turn it is. Click a line to read it and answer.
- **Talk:** ask Claude and ChatGPT the same question.
- **Chat logs:** every chat on this PC, searchable.
- **Windows:** your real Claude, ChatGPT and terminal windows, inside GRIND.

## Handy keys
| Key | What it does |
|---|---|
| 1 to 8 | go to a page |
| M | small window, and back |
| F8 | Streamer mode: hides names and messages |
| Esc | closes whatever is open |

**Mini:** M opens and closes it, Tab or 1 to 4 picks List, Scene, Dock or Strip. Right-click it to let the layouts, or the parties in Scene, take turns by themselves. They wait while you use it or have a tab pinned.

## Saving MP
- **Reply within the hour,** or start a new chat. A big chat that went cold costs far more to wake up.
- **Watching costs nothing.** Only questions, crews and plans you start from GRIND use your allowance.
- **Long chats cost more per message** than short ones. Finish a topic, then start fresh.
- **Crews** are for jobs with separate parts. One question is cheaper in a normal chat.

## What GRIND keeps, and how to delete it
Nothing here leaves your PC by itself. Besides Claude's and Codex's own folders, GRIND looks at hand-off notes and skills in `Documents/ChatGPT`, a quest board or Quest Log in `Desktop/Claude`, a `mods` folder in a project, and files your chats name.

| What | Where | How long |
|---|---|---|
| One small file per Claude tab: its folder, its last 30 moves (file names, short bits of commands) and the first 80 letters of your messages | `~/.claude/hud/party-window/tabs` | until the tab was quiet for 30 days |
| Each tab's limits and cache timer | `vitals` and `cache` beside it | the same |
| What a tab asked you, up to 200 letters | `~/.claude/hud/needs-you` | until you answer, or 30 days |
| Your settings, quests, loot, battle history (the last 1,200 fights), questions asked in GRIND and crew reports | `%APPDATA%/GRIND` | until you delete them |

- **The 30 days** are checked each time a new Claude tab starts. If you disconnect, nothing is cleaned up any more, so delete the files yourself.
- **Delete GRIND history** (in GRIND's folder) removes the first three rows now. It leaves your quests, loot and battle history, and it never touches files other programs put there.
- **It does not delete your Claude chats.** Those belong to Claude Code, in `~/.claude/projects`. GRIND only reads them.
- **Disconnect Claude** takes GRIND's entries out of Claude Code's settings. The fights stop at once in new tabs; old files stay.
- **To remove everything:** Disconnect Claude, then Delete GRIND history, then delete GRIND's folder and `%APPDATA%/GRIND`. If you added /crew, also `~/.claude/skills/crew`, and any `crew/...` branch in a git project a crew worked on. Copies of your Claude settings (`settings.json.before-grind-...`) stay in `~/.claude` until you delete them.

## What goes online
- **Never by itself:** your chats, file names or the files above.
- **When you ask:** a question to Claude or ChatGPT (with the quest or report it's about, and parts of the files that quest names), a crew job (with the project files its agents read), and Updates when you press "online too" or switch on the daily look.
- **By itself, if you have ChatGPT's Codex:** every 5 minutes its own tool is asked how much of your ChatGPT limit is left. Nothing about your work is sent. Turn it off in Settings › Files & tools: **Track ChatGPT limits**.
- **Your allowance:** questions, plans and crews use it. Watching doesn't.

## If something gets lost
- GRIND keeps the last good copy of each save beside it (`.bak`). If a save is damaged, it uses that copy by itself and keeps the damaged one as `.broken`. If you delete a save, its last good copy stays as `.bak.kept`.
- **Finished a quest too early?** There is no undo for that yet. You can add it again as a new quest.
- **A panel or room is gone?** Home and Battles both have **Reset**.
- **Start over with one thing:** close GRIND and move its file out of `%APPDATA%/GRIND`: `quests.json`, `guild.json`, `battles.json` or `settings.json`.

## Something looks wrong?
- **GRIND no longer opens after you chose the Light drawing engine** (a graphics driver update can do that): delete `%APPDATA%/GRIND/engine.cfg` and start it again.
[Open Settings](grind:settings)

- **Files & tools › Check my setup** says what's missing.
- **Files & tools › Updates** says whether a new Claude or ChatGPT version broke something.
- **Files & tools › Take the tour** walks you through the pages again.
- **Still wrong, or got an idea?** [Report a problem](grind:report) opens a form on GitHub. A free GitHub account is needed, and nothing is sent until you press the button there.
- **GRIND is open source.** You can read the code, change it, and send your fix back.
