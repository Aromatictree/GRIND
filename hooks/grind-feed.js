#!/usr/bin/env node
// GRIND's battle feed for Claude Code. Stand-alone: needs only Node. Nothing here goes online.
//   (no argument)  a hook: reads one hook event (JSON on stdin) and updates that tab's file
//   status         a status line: saves the tab's HP / MP / week numbers and prints them
//   pass           in front of a status line of your own (node grind-feed.js pass | yours): saves the same numbers, prints
//                  nothing of its own and hands yours exactly what Claude Code sent
//   install        backs up ~/.claude/settings.json, then adds the hooks and the status line (or "pass" in front of yours)
//   uninstall      takes only GRIND's own entries out of settings.json again (the small files below stay)
//   forget         deletes the small files this script wrote, and nothing else
// Files, all under ~/.claude/hud (CLAUDE_CONFIG_DIR is honoured): party-window/tabs, party-window/vitals,
// party-window/cache and needs-you, one small file per tab. Each tab file holds its folder and up to 30
// activity categories, no message bodies or command/URL arguments. It goes after 30 quiet days.
const fs = require('fs'), { spawnSync } = require('child_process'), path = require('path'), os = require('os')
const HOME = (process.env.CLAUDE_CONFIG_DIR || path.join(os.homedir(), '.claude')).replace(/\\/g, '/')
const HUD = `${HOME}/hud`, DIR = `${HUD}/party-window`
const MAX_EVENTS = 30
const EXP = { read: 1, edit: 2, test: 3, summonReturn: 10, shell: 1, agentCall: 2 }
const HOOKS = ['SessionStart', 'UserPromptSubmit', 'PreToolUse', 'PostToolUse', 'PostToolUseFailure', 'SubagentStop', 'Stop', 'PreCompact', 'Notification']
const mode = process.argv[2] || ''
const SRC = 'grind-feed'   // marks our own files: other tools may keep theirs in the same folders, and those are never touched
function forget(olderThanDays) {
  let n = 0
  for (const d of [`${DIR}/tabs`, `${DIR}/vitals`, `${DIR}/cache`, `${HUD}/needs-you`]) for (const f of fs.existsSync(d) ? fs.readdirSync(d) : []) {
    const p = `${d}/${f}`
    try { if (f.endsWith('.json') && fs.lstatSync(p).isFile() && Date.now() - fs.statSync(p).mtimeMs >= olderThanDays * 864e5 && JSON.parse(fs.readFileSync(p, 'utf8')).src === SRC) { fs.unlinkSync(p); n++ } } catch {}
  }
  return n
}

const clip = (s, n) => { s = String(s || '').replace(/\s+/g, ' ').trim(); return s.length > n ? s.slice(0, n - 1) + '…' : s }
const okId = s => /^[\w-]+$/.test(s || '')
function save(file, data) {
  fs.mkdirSync(path.dirname(file), { recursive: true })
  const tmp = `${file}.${process.pid}.tmp`
  fs.writeFileSync(tmp, JSON.stringify(data))
  for (let i = 0; ; i++) {   // Windows says no while another program has the file open for a moment
    try { return fs.renameSync(tmp, file) } catch { if (i >= 5) { try { fs.unlinkSync(tmp) } catch {} return } nap(15) }
  }
}
const nap = ms => Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms)
// Claude runs tools side by side, so several copies of this script can want one tab's file at once: they take turns.
// (2026-12-27: without this, 3 of 40 moves were counted.) Never longer than 8 seconds (Claude Code
// stops a hook after 10), and a lock left by a crash is ignored after 5. With 2 seconds, a very busy PC still lost moves.
function inTurn(file, job) {
  const lock = `${file}.lock`, t0 = Date.now()
  fs.mkdirSync(path.dirname(file), { recursive: true })
  let mine = false
  while (!mine && Date.now() - t0 < 8000) {
    try { fs.closeSync(fs.openSync(lock, 'wx')); mine = true } catch {
      try { if (Date.now() - fs.statSync(lock).mtimeMs > 5000) fs.unlinkSync(lock) } catch {}
      nap(5 + Math.random() * 10)
    }
  }
  try { job() } finally { if (mine) try { fs.unlinkSync(lock) } catch {} }
}
function stdin(cb) {
  let raw = ''
  process.stdin.on('data', d => (raw += d))
  process.stdin.on('end', () => { try { cb(JSON.parse(raw || '{}')) } catch {} })
}

// Ranger = reads and searches, Attacker = edits, Healer = tests, Mage = shell commands, Summoner = agent messages
function heroFor(tool) {
  if (/^(Read|Grep|Glob|LS|WebFetch|WebSearch|ToolSearch)$|^mcp__.*(read|get|list|search|fetch|query)/i.test(tool)) return 'stranger'
  if (/^(Edit|Write|MultiEdit|NotebookEdit)$/.test(tool)) return 'kite'
  if (/^(Bash|PowerShell)$/.test(tool)) return 'mage'
  if (/^(SendMessage|ListAgents|TaskOutput|TaskStop)$/.test(tool)) return 'summoner'
  return 'lead'
}
const isTest = cmd => /(^|[\s"'\\/&;|])(run_all|run_tests?|pytest|jest|vitest|gut|test(s)?(\.cmd|\.ps1|\.bat|\.sh)?)([\s"'\\/&;|.]|$)|\bnpm (run )?test\b/i.test(cmd || '')
function size(t, now) {
  if (t.calls >= 50 || t.summons >= 3 || now - t.startedAt >= 20 * 60e3) return 'boss'
  return t.calls >= 10 || t.tests >= 1 || t.summons >= 1 ? 'party' : 'solo'
}
const KNOWN_TOOLS = new Set(['Read','Grep','Glob','LS','WebFetch','WebSearch','ToolSearch','Edit','Write','MultiEdit','NotebookEdit','Bash','PowerShell','Task','Agent','SendMessage','ListAgents','TaskOutput','TaskStop','TodoWrite','TaskCreate','TaskUpdate'])
const safeTool = tool => KNOWN_TOOLS.has(tool) ? tool : String(tool).startsWith('mcp__') ? 'MCP tool' : 'Tool'
const legacyText = e => ({prompt:'Prompt submitted', tool:'Tool used', summon:'Agent summoned', return:'Agent returned', test:'Test activity', hit:'Tool failed', turn:'Victory', compact:'Rest at the save point'})[e.kind] || 'Activity'
function describe(tool, i) {
  // Arguments and even natural-language descriptions may contain secrets. Keep only the tool category.
  return safeTool(tool)
}

// Store only a fixed label ID, never arbitrary notification or question text.
const questionIds = new Map([["can i run the tests?", "q0"], ["which database are we migrating?", "q1"], ["should i run the tests?", "q2"], ["can i run tests?", "q3"], ["should i continue?", "q4"], ["can i proceed?", "q5"], ["should i proceed?", "q6"], ["which option do you prefer?", "q7"], ["which branch should i use?", "q8"], ["which environment should i use?", "q9"], ["which database should i use?", "q10"], ["which version should i use?", "q11"], ["do you want me to continue?", "q12"], ["should i commit these changes?", "q13"], ["can i commit these changes?", "q14"], ["should i run the build?", "q15"], ["should i apply these changes?", "q16"], ["can i install dependencies?", "q17"], ["do you want me to run the tests?", "q18"], ["should i make a backup?", "q19"]])
function questionId(value, fallback) {
  if (typeof value !== 'string' || value.length > 240) return fallback
  const key = value.trim().toLowerCase()
  if (questionIds.has(key)) return questionIds.get(key)
  if (/\bdatabases?\b/.test(key)) return 'database'
  if (/\btests?\b/.test(key)) return 'tests'
  return fallback
}

function hook(ev) {
  const sid = ev.session_id, name = ev.hook_event_name, now = Date.now()
  if (!okId(sid)) return
  if (name === 'SessionStart') forget(30)
  const marker = HUD + '/needs-you/' + sid + '.json'
  if (name === 'PreToolUse' && ev.tool_name === 'AskUserQuestion') {
    const code = questionId(ev.tool_input?.questions?.[0]?.question, 'choice')
    save(marker, {src:SRC, at:now, cwd:ev.cwd, code, message:'Claude needs your attention'})
  }
  if (name === 'Notification') {
    if (ev.notification_type === 'idle_prompt') return
    let code = questionId(ev.message, ev.notification_type === 'permission_prompt' ? 'permission' : '')
    if (!code || code === 'permission') {
      try {
        const last = JSON.parse(fs.readFileSync(marker, 'utf8'))
        if (last.src === SRC && now >= last.at && now - last.at < 30000 && Array.from(questionIds.values()).includes(last.code)) code = last.code
      } catch {}
    }
    save(marker, {src:SRC, at:now, cwd:ev.cwd, code, message:'Claude needs your attention'})
    return
  }
  if (['SessionStart', 'UserPromptSubmit', 'PostToolUse', 'PostToolUseFailure', 'Stop'].includes(name)) try { fs.unlinkSync(`${HUD}/needs-you/${sid}.json`) } catch {}
  const file = `${DIR}/tabs/${sid}.json`
  inTurn(file, () => move(ev, file, now))
}
function move(ev, file, now) {
  const sid = ev.session_id, name = ev.hook_event_name
  const cwd = String(ev.cwd || '').replace(/\\/g, '/')
  let f
  try { f = JSON.parse(fs.readFileSync(file, 'utf8')) } catch {}
  if (!f || !Array.isArray(f.events)) f = { v: 1, src: SRC, sessionId: sid, name: path.basename(cwd) || 'Claude', cwd, state: 'waiting', updatedAt: 0, turn: null, lastPromptAt: null, lastTurnEndAt: null, vitals: null, summonsOut: [], events: [], battle: {} }
  // Old copies may have saved sensitive text. Minimize this tab when it is next updated.
  if (f.privacy !== 2) { f.events = f.events.map(e => ({ kind: e.kind, at: e.at, by: e.by, ok: e.ok, text: legacyText(e) })); f.summonsOut = (f.summonsOut || []).map(e => ({ ally: 'Ally', task: 'Agent task', startedAt: e.startedAt })); f.privacy = 2 }
  const exp = (who, n) => { f.battle[who] = (f.battle[who] || 0) + n }
  const push = e => { f.events = [...f.events, { ...e, at: now, text: clip(e.text, 80) }].slice(-MAX_EVENTS) }
  const newTurn = () => ({ startedAt: now, calls: 0, hits: 0, tests: 0, summons: 0, size: 'solo' })
  const tool = String(ev.tool_name || ''), input = ev.tool_input || {}
  const test = /^(Bash|PowerShell)$/.test(tool) && isTest(input.command)
  if (name === 'UserPromptSubmit') {
    f.state = 'working'; f.lastPromptAt = now; f.turn = newTurn()
    push({ kind: 'prompt', text: 'Prompt submitted' })
  } else if (name === 'PreToolUse') {
    if (!f.turn) f.turn = newTurn()
    f.state = 'working'; f.turn.calls++
    if (tool === 'Task' || tool === 'Agent') {
      const ally = ['Explore', 'Plan', 'general-purpose'].includes(input.subagent_type) ? input.subagent_type : 'Ally'
      f.turn.summons++
      f.summonsOut = [...(f.summonsOut || []), { ally, task: 'Agent task', startedAt: now }]
      push({ kind: 'summon', text: 'Agent summoned', by: 'summoner' })
      exp('summoner', EXP.agentCall)
    } else if (test) {
      f.turn.tests++
      push({ kind: 'test', text: describe(tool, input), by: 'abe' })
    } else {
      const by = heroFor(tool)
      push({ kind: 'tool', text: describe(tool, input), by })
      const n = { stranger: EXP.read, kite: EXP.edit, mage: EXP.shell, summoner: EXP.agentCall }[by]
      if (n) exp(by, n)
    }
  } else if (name === 'PostToolUse' || name === 'PostToolUseFailure') {
    const r = ev.tool_response
    const failed = name === 'PostToolUseFailure' || (r && typeof r === 'object' && (r.is_error === true || r.interrupted === true))
    if (test) {
      push({ kind: 'test', text: failed ? 'tests failed' : 'tests passed', by: 'abe', ok: !failed })
      if (!failed) exp('abe', EXP.test)
    } else if (failed) {
      if (f.turn) f.turn.hits++
      push({ kind: 'hit', text: `${safeTool(tool)} failed`, by: heroFor(tool) })
    }
  } else if (name === 'SubagentStop') {
    const back = (f.summonsOut || []).shift()
    if (back) {
      push({ kind: 'return', text: `${back.ally} is back` })
      exp(/explore/i.test(back.ally) ? 'stranger' : /plan|fork/i.test(back.ally) ? 'kite' : 'abe', EXP.summonReturn)
    }
  } else if (name === 'Stop') {
    f.state = 'waiting'; f.lastTurnEndAt = now
    push({ kind: 'turn', text: 'Victory', ok: true })
  } else if (name === 'PreCompact') push({ kind: 'compact', text: 'Rest at the save point' })
  if (f.turn) f.turn.size = size(f.turn, now)
  f.updatedAt = now
  save(file, f)
}

function numbers(d) {
  const left = u => (typeof u === 'number' ? Math.max(0, Math.round(100 - u)) : null)
  const iso = s => (typeof s === 'number' ? new Date(s * 1000).toISOString() : undefined)
  const five = d.rate_limits?.five_hour, week = d.rate_limits?.seven_day, c = d.prompt_cache
  const v = { src: SRC, hp: left(d.context_window?.used_percentage), mp: left(five?.used_percentage), mpReset: iso(five?.resets_at), wk: left(week?.used_percentage), wkReset: iso(week?.resets_at), costUsd: d.cost?.total_cost_usd }
  if (okId(d.session_id)) {
    save(`${DIR}/vitals/${d.session_id}.json`, v)
    if (c) save(`${DIR}/cache/${d.session_id}.json`, { src: SRC, warm: c.warm, ttl: c.ttl, expiresAt: c.expires_at, hitRatio: c.hit_ratio, misses: c.misses, recacheIfCold: c.recache_tokens_if_cold, at: Date.now() })
  }
  return v
}
function status(d) {
  const v = numbers(d)
  console.log([['HP', v.hp], ['MP', v.mp], ['week', v.wk]].filter(x => x[1] !== null).map(x => `${x[0]} ${x[1]}%`).join('  ·  ') || 'GRIND')
}

// Yours comes first: whatever goes wrong here, it still gets its input, byte for byte.
// Two ways. With Git Bash (and on Mac or Linux) a plain pipe in the same shell:   node grind-feed.js pass | yours
// Without it Claude Code uses PowerShell, whose pipes can change the text (a mark in front, ? for ü), so this script starts
// yours itself:   node grind-feed.js pass <yours, in base64>
function pass(coded) {
  const got = []
  process.stdout.on('error', () => {})   // a status line that never reads its input closes the pipe early
  process.stdin.on('data', d => got.push(d))
  process.stdin.on('end', () => {
    const raw = Buffer.concat(got)
    if (coded) {
      const has = f => (process.env.PATH || process.env.Path || '').split(path.delimiter).some(p => p && fs.existsSync(path.join(p, f)))
      const r = spawnSync(has('pwsh.exe') ? 'pwsh' : 'powershell', ['-NoProfile', '-Command', Buffer.from(coded, 'base64').toString('utf8')], { input: raw, stdio: ['pipe', 'inherit', 'inherit'], windowsHide: true })
      process.exitCode = r.status ?? 1
    } else process.stdout.write(raw)
    try { numbers(JSON.parse(raw.toString('utf8'))) } catch {}
  })
}

// Ours = this very copy, or another copy of GRIND whose folder is gone (moved or deleted). A second copy that still exists keeps its entries.
const ME = __filename.replace(/\\/g, '/').toLowerCase()
const copyIn = x => { const c = String(x?.command || '').replace(/\\/g, '/'); return (c.match(/"([^"]*grind-feed\.js)"/) || c.match(/(\S*grind-feed\.js)/) || [])[1] }
function mine(x) {
  const at = copyIn(x)
  return !!at && (at.toLowerCase() === ME || !fs.existsSync(at))
}
// Your own status line behind ours. { ...\n} keeps several commands together.
const OURS = /^node "[^"]*grind-feed\.js" pass (\| )?/
const gitBash = () => process.platform !== 'win32' || !!process.env.CLAUDE_CODE_GIT_BASH_PATH || spawnSync('where', ['git'], { windowsHide: true }).status === 0
const behind = (cmd, yours) => !gitBash() ? `${cmd} pass ${Buffer.from(yours, 'utf8').toString('base64')}` : `${cmd} pass | ` + (/[;&\n]/.test(yours) ? `{ ${yours}\n}` : yours)
function yoursFrom(command) {
  const m = String(command).match(OURS), y = String(command).slice(m[0].length)
  if (!m[1]) return Buffer.from(y, 'base64').toString('utf8')
  return y.startsWith('{ ') && y.endsWith('\n}') ? y.slice(2, -2) : y
}
const others = s => [...new Set([...Object.values(s.hooks || {}).flat().flatMap(g => g?.hooks || []), s.statusLine].map(copyIn).filter(p => p && p.toLowerCase() !== ME))]
// Takes GRIND's entries out. An event left with nothing goes too, unless its list was empty before GRIND came (was = your file from back then).
function strip(s, was) {
  let out = 0
  for (const k of Object.keys(s.hooks || {})) {
    if (!Array.isArray(s.hooks[k]) || !s.hooks[k].some(g => Array.isArray(g?.hooks) && g.hooks.some(mine))) continue   // nothing of ours: not touched, also when it's empty
    s.hooks[k] = s.hooks[k].flatMap(g => {
      if (!Array.isArray(g?.hooks) || !g.hooks.some(mine)) return [g]
      const rest = g.hooks.filter(h => !mine(h))
      return rest.length ? [{ ...g, hooks: rest }] : []
    })
    out++
    if (!s.hooks[k].length && !(Array.isArray(was?.hooks?.[k]) && !was.hooks[k].length)) delete s.hooks[k]
  }
  if (out && !Object.keys(s.hooks).length && !(was?.hooks && !Object.keys(was.hooks).length)) delete s.hooks
  if (mine(s.statusLine)) {
    if (OURS.test(s.statusLine.command)) s.statusLine = { ...s.statusLine, command: yoursFrom(s.statusLine.command) }
    else delete s.statusLine
  }
}
const has = s => [...Object.values(s.hooks || {}).flat().flatMap(g => g?.hooks || []), s.statusLine].some(mine)
// Your files from before GRIND, newest first: the backups without an entry of ours.
function clean() {
  const l = []
  for (const f of fs.readdirSync(HOME).filter(f => f.startsWith('settings.json.before-grind-')).sort().reverse()) try {
    const raw = fs.readFileSync(`${HOME}/${f}`, 'utf8'), b = JSON.parse(raw.replace(/^\uFEFF/, ''))
    if (b && typeof b === 'object' && !has(b)) l.push({ raw, b })
  } catch {}
  return l
}
// The one that is the same as s, letter for letter (tabs, line ends), when nothing but GRIND's entries changed since. '' = there was none.
function before(s, all) {
  const same = all.find(x => JSON.stringify(x.b) === JSON.stringify(s))
  return same ? same.raw : !all.length && !Object.keys(s).length ? '' : null
}
function setup(add) {
  const file = `${HOME}/settings.json`
  if (add && /[$`%!"\r\n]/.test(__filename)) return console.log('GRIND\'s folder has characters that are unsafe in shell commands. Move GRIND to another folder, then run this again. Nothing was changed.')
  let s = {}, raw0 = null
  if (!fs.existsSync(HOME)) return console.log(`No Claude Code folder at ${HOME}. Start Claude Code once, then run this again.`)
  if (fs.existsSync(file)) {
    raw0 = fs.readFileSync(file, 'utf8')
    const raw = raw0.replace(/^\uFEFF/, '')
    try { s = JSON.parse(raw) } catch { return console.log(`${file} isn't valid JSON, so nothing was changed. Fix that file first.`) }
    if (!s || typeof s !== 'object' || Array.isArray(s)) return console.log(`${file} holds no settings ({ ... }), so nothing was changed. Fix that file first.`)
    const bak = `${file}.before-grind-${new Date().toISOString().replace(/[:.]/g, '-')}`
    fs.copyFileSync(file, bak)
    if (fs.readFileSync(bak, 'utf8').replace(/^\uFEFF/, '') !== raw) return console.log('The backup could not be checked, so nothing was changed.')
    console.log(`Backup: ${bak}`)
  }
  const had = has(s), all = had ? clean() : []; strip(s, all[0]?.b)
  const was = add || !had ? null : before(s, all)
  if (add) {
    const cmd = `node "${__filename.replace(/\\/g, '/')}"`
    s.hooks = s.hooks || {}
    for (const k of HOOKS) s.hooks[k] = [...(s.hooks[k] || []), { ...(/Tool/.test(k) ? { matcher: '*' } : {}), hooks: [{ type: 'command', command: cmd, timeout: 10 }] }]
    const sl = s.statusLine, yours = sl && typeof sl.command === 'string' && sl.command.trim() ? sl.command : ''
    if (!sl) s.statusLine = { type: 'command', command: `${cmd} status` }
    else if (!/grind-feed\.js/.test(yours)) {   // another copy of GRIND already saves the numbers, in the same folder
      if (yours) { s.statusLine = { ...sl, command: behind(cmd, yours) }; console.log('Your own status line stays as it is. GRIND reads HP, MP and the week on the way to it.') }
      else console.log('Your status line could not be shared, so it was left alone. HP, MP and the week stay empty: see README, "Usage numbers".')
    }
  }
  // Never written over in place: a new file beside it, read back and checked, then swapped in. If the power goes in between, the old one is still whole.
  if (add || had) {
  const text = was || JSON.stringify(s, null, 2) + '\n', tmp = `${file}.grind-new`
  try {
    fs.writeFileSync(tmp, text, { flush: true })
    if (fs.readFileSync(tmp, 'utf8') !== text) throw new Error('the new file could not be checked')
    if ((fs.existsSync(file) ? fs.readFileSync(file, 'utf8') : null) !== raw0) throw new Error('another program changed settings.json just now. Run this again')
    for (let i = 0; ; i++) try { was === '' ? (fs.unlinkSync(tmp), fs.unlinkSync(file)) : fs.renameSync(tmp, file); break } catch (e) { if (i >= 20) throw e; nap(50) }
  } catch (e) {
    try { fs.unlinkSync(tmp) } catch {}
    process.exitCode = 1
    return console.log(`Nothing was changed: ${e.message}.`)
  }
  }
  if (others(s).length) console.log('Another copy of GRIND is still connected too: ' + others(s).join(', ') + '. Run its own Disconnect Claude if you don\'t want both.')
  console.log(add ? 'Connected. Open a NEW Claude Code tab, then start GRIND. Keep this folder where it is.' : `GRIND's entries are gone from settings.json. Its small activity files are still in ${DIR}: "Delete GRIND history" removes them. The settings backups (settings.json.before-grind-...) stay in ${HOME}; delete them yourself when you no longer need them.`)
}

if (mode === 'install') setup(true)
else if (mode === 'uninstall') setup(false)
else if (mode === 'forget') console.log(`${forget(0)} files deleted. Files from other programs were left alone.`)
else if (mode === 'status') stdin(status)
else if (mode === 'pass') pass(process.argv[3])
else stdin(hook)
