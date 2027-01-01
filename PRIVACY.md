# Privacy and data handling — GRIND Windows beta

GRIND is a Windows desktop companion to AI coding tools. It is not a remote administration service. It runs with the permissions of the account starting it. It is not a security sandbox and cannot guarantee the behavior of the AI coding tools, the operating system, or files opened in other programs.

## Local monitoring and consent

Reset history keeps up to 2,048 local events in resets.json, including estimated refill times, detection times, percentage used, first observed activity when available and manual credit-use records. These are local observations and may be incomplete.

Try the demo first. It is designed to use simulated sessions instead of real project data. Connecting Claude Code adds user-level hooks and a status line after making a backup of its settings. Disconnect Claude removes GRIND's own entries. Installing alone does not authorize sending project files to AI services. The wizard explains the connection options.

Mini List can show a matching question from a fixed set, or a category such as a permission request. The local waiting marker stores only a predefined code for this preview. Unrecognized text is never copied into the preview. Streamer mode hides the preview.

The .18 hook keeps the session identifier, working folder, timestamps, activity categories, state, counters and reported usage. It deliberately does **not** store raw prompt, command, query, URL, filename, free-form agent task description or notification text in new hook events. Older versions (including .15) could store excerpts of these. A tab's older GRIND events are minimized when that tab next updates under the new hook; other dormant files may remain until cleanup. Existing Claude/Codex transcripts and other GRIND caches have separate retention behavior.

| Local location | What it may contain | Retention / removal |
| --- | --- | --- |
| `~/.claude/hud/party-window/tabs`, `vitals`, `cache`, `~/.claude/hud/needs-you` | Session IDs, folders, activity and usage; older copies may contain private text | GRIND-owned entries expire after 30 quiet days on a later session start; Delete GRIND history removes GRIND-owned entries immediately. It is not a forensic eraser. |
| `~/.claude/settings.json.before-grind-*` | Backups of user settings, which may contain credentials or environment values | Remain until the owner removes them; do not share. |
| `%APPDATA%/GRIND` | Settings, quest records, saves and backups, review lists, cached replies, explicit Comms requests/answers and Crew jobs/reports | Remain until removed by the user. Uninstall may offer save removal; back up first. |
| Existing Claude and Codex session folders | Provider-generated conversation logs, paths, and usage | May be read for enabled session views. GRIND does not own these logs or delete them. |
| A project chosen for Crew | Worktrees, branches, reports and test artifacts | Review changes; remove unwanted worktrees and branches through normal Git tools. |

## Network and actions

Passive monitoring does not require a new AI prompt. The hook itself makes no network requests. No GRIND-operated telemetry endpoint or remote listener was identified in the reviewed application code; independent runtime testing has limits.

* Update checks may connect to the npm registry, GitHub raw content, and the GRIND GitHub releases API, using HTTPS. The .16 candidate limits these requests to three exact update endpoints and disallows redirects. Services receive ordinary connection metadata such as IP address and user agent. The app does not automatically install GRIND updates.
* Optional ChatGPT limit tracking can run the installed Codex CLI app-server, asking for account rate limits. It may contact OpenAI through your authenticated client. This does not necessarily consume model tokens.
* Talk, Crew, update-plan generation, and AI-assisted explanations explicitly send request context using your installed authenticated Claude/Codex clients. This can include questions, project files, handoff text, and agent-selected content. Their own privacy and billing terms apply.
* Crew can edit projects in worktrees and may run the test command that the user approves, with the user's permissions. A read-only mode or a restricted tool list is not a guarantee of confidentiality. Only choose projects and commands you trust. Never supply a project containing credentials or private content you are not permitted to share.
* You can open links, documents and folders. Treat links and documents as untrusted unless you know the author. The .16 candidate rejects explicit network/device paths in several review paths and routes unknown/executable extensions to Explorer rather than opening them. It does not establish a full filesystem sandbox; mapped drives, junctions, external document handlers and other routes still require testing.

For less exposure, leave ChatGPT tracking and automatic review discovery off, disable any daily update check, do not use Talk/Crew, and do not dock unrelated applications. Existing settings may need adjustment; .16 changes defaults for new profiles, not previously saved preferences. Before sharing screenshots or support logs, enable Streamer mode and manually inspect and redact them.

## Removal and security reports

Close GRIND, disconnect its Claude integration using the matching GRIND installation, and open a fresh Claude session. Use the matching Delete GRIND history option if you want to remove the small activity files. Remove the app separately from your saves and review any settings backups or Crew branches. Never delete the provider's original logs or account settings just to remove GRIND.

Report suspected vulnerabilities privately to the maintainers. Do not put credentials, private transcripts or exploit details in a public issue. See SECURITY.md. This notice describes the inspected behavior and proposed changes, not a certification.
