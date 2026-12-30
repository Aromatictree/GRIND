# GRIND

*Gamified Real-work Interface for Nerdy Devs*

Your Claude Code tabs are an RPG party. When Claude reads a file, the archer shoots. An edit is a sword swing. A command that
fails hits the party. The chat's context is HP, and your 5-hour limit is the MP bar.

GRIND is a free Windows app that sits beside your chats. It shows what each one is doing, which one needs you, and how much
of your limit is left. The code is open source.

**Watching your tabs and the animations use no extra AI tokens. The features that ask an AI do:** see
[What uses your AI allowance](#what-uses-your-ai-allowance).

- **Every tab is a battle room.** Reads and searches are arrows, edits are sword swings, tests are healing spells, errors
  hit the party. The chat's context is HP. The 5-hour limit is MP.
- **Battle reports.** When a reply ends: tokens, MP used, a grade and a remark. Click one to watch the fight again.
- **Whose turn is it?** One line per tab: what it finished, what it needs from you, and a box to answer it.
- **Crews.** Several Claude agents take one job, show you their plan, check each other and write a report. They build on a
  copy, and nothing is merged into your project until you say yes. Then copy the report into the chat that needs it.
- **What it went to.** Tokens per quest, hours per project, the week by tab, prompt-cache timers.
- **A guild.** Finished quests give EXP and loot. There is a kitchen, alchemy, a bestiary and 3D dice.
- **2D, 3D or both, your choice.** The installer asks, and you can add or take out either later. Battles and the town each have their own switch. The 3D town is a small square you can walk around in; the
  2D town is one page of shortcuts.
- **Read your AIs' notes.** Notes, pictures and test lists your chats mention open right inside, with buttons to answer.
- **Updates.** When Claude Code or ChatGPT changes, GRIND can check that everything still fits and ask Claude for a plan.
- **ChatGPT too.** Its Work and Codex chats get rooms of their own, and it can give a crew's work a second look. Ordinary
  ChatGPT chats can't have rooms: they leave no log on your PC.

**Still being worked on:** the dice artwork, and how much memory GRIND uses.

## Start

**Early release:** it has only been tested on one PC so far. If something breaks, please
[report it](https://github.com/Aromatictree/GRIND/issues/new).

1. [Download the newest version](https://github.com/Aromatictree/GRIND/releases/latest). Take **`GRIND-Setup-….exe`**: it asks for 2D, 3D or both and for
   a folder, needs no administrator rights and goes online for nothing. Or take **the plain zip** (2D and 3D in it) and unzip the whole folder somewhere it can stay.
2. Double-click `GRIND demo.cmd` in GRIND's folder to look around first: eight pretend tabs, some fighting and some resting. The demo reads none
   of your files and saves nothing (Godot, the engine, keeps a small log).
3. Double-click `Connect Claude.cmd` once (needs [Node.js](https://nodejs.org)). It backs up Claude Code's `settings.json`,
   then adds GRIND's entries.
4. Open a new Claude Code tab, start `GRIND.exe`, follow the short setup. It can also do step 3 for you, and it tests the
   connection. Run it again any time: Settings > Files & tools.

**Windows will warn you.** GRIND isn't signed, so the first start of the installer (or of GRIND, with the zip) shows "Windows protected your PC" with an unknown publisher:
*More info*, then *Run anyway*. The `.cmd` files can ask too. You can compare the file's SHA-256 with the one on the release page
first. If Smart App Control is on (some newer Windows 11 PCs), Windows will most likely block GRIND, and it has no exception for
single apps. Please don't switch that protection off just for GRIND.

You need 64-bit Windows (tested on Windows 11) and a graphics card with Vulkan. If GRIND ever stops opening after you chose the Light drawing engine in Settings, delete `%APPDATA%\GRIND\engine.cfg`. There is no Mac or Linux version. To remove it, run `Disconnect Claude.cmd` first. Then use Windows Settings > Apps > Installed apps, or with the zip delete the folder.

## 2D and 3D
`GRIND.exe` holds what both need; `GRIND-2D.pck` and `GRIND-3D.pck` beside it are the two parts. 2D alone saves about 11 MB. 3D alone
takes as much as both, because 3D uses the 2D pictures too. If a part is missing or damaged, GRIND starts with the other one and
Settings > Performance says why. To add, take out or repair a part, run the installer again. With the zip, delete one of the two files to take it out.

## Updating
With the installer: close GRIND and run the new one. It finds your GRIND, also one you unzipped yourself if Claude is connected to it (else pick its folder).
With the zip: close GRIND, unzip the new version over the old folder and let Windows replace the files. Your quests, loot, history and settings
stay: they're in `%APPDATA%\GRIND`, not in this folder. If you'd rather use a new folder, run `Disconnect Claude.cmd` in the old one
first, then `Connect Claude.cmd` in the new one. GRIND only looks for new versions when you ask on the Updates page (Settings >
Files & tools) or switch on its daily look. It never updates itself.

## Usage numbers
HP, MP and the week come from Claude Code's status line. If you have a status line of your own, it keeps showing exactly what it
showed: Connect Claude only puts a small step in front of it that saves those numbers, and Disconnect Claude gives your own line
back as it was. (Connected with an older GRIND? Run `Connect Claude.cmd` once more.)

Still empty after a reply in a new tab? A project can set its own `statusLine` in its `.claude/settings.json`, and that one wins in
that project. To use GRIND's own line instead, set `statusLine` in `~/.claude/settings.json` to
`{"type": "command", "command": "node \"C:/path/to/GRIND/hooks/grind-feed.js\" status"}` with your real path.

## What uses your AI allowance
Watching your tabs and all the animations use no extra AI tokens. GRIND reads files that are already on your PC. Checking your
limits and looking for updates use none either.

These ask an AI, and only when you start them:
- **Comms > Talk:** each question goes to Claude, ChatGPT or both.
- **Comms > Crew:** the plan, every agent, a changed plan, and *Talk about it* under a report. Every crew agent is a full Claude
  chat. *ChatGPT checks too* also uses your ChatGPT allowance.
- **Updates > Suggest a plan:** one question to Claude.

They run through the Claude Code and Codex tools you're signed in to. That's your plan's allowance, or your API bill if you use a key.

## What stays on your PC
Once connected, GRIND keeps one small file per Claude Code tab in `~/.claude/hud`: its folder, its limits, its last 30 moves
(file names, bits of commands) and the first 80 letters of your messages. A second small file holds what a tab last asked you
(200 letters). **That can include private text,** so don't post those files. GRIND never sends them anywhere. Files that were quiet for
30 days are deleted the next time a Claude tab starts, as long as GRIND is connected. GRIND's own saves (quests, loot, battle history, crew reports)
are in `%APPDATA%\GRIND`.

`Delete GRIND history.cmd` deletes those small files now. It doesn't touch your Claude chats (Claude Code keeps those in
`~/.claude/projects`), or your quests, loot and battle history. GRIND keeps the last good copy of each save beside it (`.bak`).

To remove everything: run `Disconnect Claude.cmd`, then `Delete GRIND history.cmd`, remove GRIND (Installed apps, or delete
its folder) and delete `%APPDATA%\GRIND`; the installer's *Also remove my saves* puts that folder in the Recycle Bin. If you added the /crew command, also delete `~/.claude/skills/crew`; a crew that worked on a git project can leave a
branch named `crew/...` there. The backups of your settings (`settings.json.before-grind-...`) stay in `~/.claude` until you delete them.
Before you share a screenshot, press F8: Streamer mode hides names and messages.

## What a crew may do
- Its agents can't run commands. They read and write files in their own folder or copy.
- For Build and Debug, git makes a branch called `crew/...` and a working copy. The card shows the project, the branch, the
  starting commit, the changed files and where they would go, before you press *Bring it in*.
- **Your test command is the exception:** if you give one, GRIND runs it on that copy with your own rights, like any
  command you'd type yourself. Agents wrote the code it runs.

## What it reads and sends
If they exist, GRIND also reads: hand-off notes and skills in `Documents/ChatGPT`, a quest board or Quest Log in `Desktop/Claude`, a
`mods` folder in a project, and files your chats name (only to show them to you).

It reads the files Claude Code (`~/.claude`) and Codex (`~/.codex`) already keep on your PC, after you allow it. There is
no account, no server of ours and no tracking.

**By itself:** if ChatGPT's Codex is installed, GRIND asks that tool every 5 minutes how much of your ChatGPT limit is left. That
sends nothing about your work. Switch it off in Settings > Files & tools: *Track ChatGPT limits*.

**Only when you ask for it:**
- questions you ask an AI inside GRIND, with the quest or report they are about and parts of the files that quest names
- jobs you give a crew. Agents can read the project you pick and, for research, open web pages. If you switch on "ChatGPT
  checks too", what it checks goes to ChatGPT.
- the Updates page, when you press "online too" or switch on the daily look: it asks npm for Claude Code's newest version number and GitHub for its
  list of changes and for a newer GRIND

## From source
Open the folder in **Godot 4.8** and press F5. `dock/build.cmd` builds the small helper that brings your real chat windows
into the app. The Crew engine is `chat/crew.js`; it runs agents with `--restricted`, and besides `git` it only
runs your own test command. A crew's git calls never start your project's git hooks.

## How it was made
Built with Claude (most of the code was written by AI, directed, tested and decided on by a person) in Godot 4.8. Who made
the art, with which tools, and which ideas came from other people: [CREDITS.md](CREDITS.md), also in the app under Settings >
About & credits.

Code: MIT. The art has its own terms (see the credits). GRIND isn't made or endorsed by Anthropic or OpenAI.
