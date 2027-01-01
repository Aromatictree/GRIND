#!/usr/bin/env node
// Is anything newer, and does GRIND still fit it? (2026-12-25)
//   node updates.js look <request.json>    {out, claude, codex, home, codexHome, online, seen, repo, version}
//   node updates.js claude <request.json>  runs Claude Code's own `claude update` (only from the button)
// Offline it only compares what's installed with what GRIND relies on: no tokens, nothing sent. Online it also asks npm for the newest
// version number, GitHub for Claude Code's change list, and GRIND's own release page when there is one. Nothing about you is sent.
const fs = require('fs'), path = require('path'), { spawnSync } = require('child_process')
const mode = process.argv[2], req = JSON.parse(fs.readFileSync(process.argv[3], 'utf8'))
const save = o => { fs.writeFileSync(req.out + '.tmp', JSON.stringify(o)); fs.renameSync(req.out + '.tmp', req.out) }
// Claude Code from npm can be a script instead of a program: that one is started with this same Node
const viaNode = x => /\.[cm]?js$/i.test(x || '')
const run = (cmd, args, ms = 20000) => { const r = spawnSync(viaNode(cmd) ? process.execPath : cmd, viaNode(cmd) ? [cmd, ...args] : args, { encoding: 'utf8', windowsHide: true, timeout: ms, maxBuffer: 16e6 }); return { ok: r.status === 0, text: `${r.stdout || ''}${r.stderr || ''}`.trim() } }
const ver = t => (String(t).match(/\d+\.\d+\.\d+/) || [''])[0]
const newer = (a, b) => { const x = a.split('.').map(Number), y = b.split('.').map(Number); for (let i = 0; i < 3; i++) if (x[i] !== y[i]) return x[i] > y[i]; return false }
const allowedEndpoints = new Set(['https://registry.npmjs.org/@anthropic-ai/claude-code/latest', 'https://raw.githubusercontent.com/anthropics/claude-code/main/CHANGELOG.md', 'https://api.github.com/repos/Aromatictree/GRIND/releases/latest'])
const get = async (url, as = 'json') => { if (!allowedEndpoints.has(url)) throw new Error('Unexpected update endpoint'); const r = await fetch(url, { redirect: 'error', signal: AbortSignal.timeout(15000), headers: { 'user-agent': 'GRIND' } }); if (!r.ok) throw new Error(`${new URL(url).host} answered ${r.status}`); return r[as]() }

if (mode === 'claude') {
  const before = ver(run(req.claude, ['--version']).text), r = run(req.claude, ['update'], 5 * 60e3), after = ver(run(req.claude, ['--version']).text)
  save({ ok: r.ok, before, after, said: r.text.slice(-600) }); process.exit(0)
}

// What GRIND relies on, checked against what's on this PC. `use` says what stops working without it.
const checks = []
const check = (name, use, f) => { let why = ''; try { why = f() } catch (e) { why = e.message } checks.push({ name, use, ok: why === '' , skip: why === null, why: why || '' }) }
const latest = (dir, end, depth, most) => { const all = []; const go = (d, n) => { for (const e of fs.existsSync(d) ? fs.readdirSync(d, { withFileTypes: true }) : []) { const p = path.join(d, e.name); if (e.isDirectory()) { if (n > 0) go(p, n - 1) } else if (e.name.endsWith(end)) all.push({ p, t: fs.statSync(p).mtimeMs }) } }; go(dir, depth); return all.sort((a, b) => b.t - a.t).slice(0, most).map(x => x.p) }
const newest = (dir, end, depth = 0) => latest(dir, end, depth, 1)[0] || null
const tail = (p, n) => { const s = fs.statSync(p).size, f = fs.openSync(p, 'r'), b = Buffer.alloc(Math.min(n, s)); fs.readSync(f, b, 0, b.length, s - b.length); fs.closeSync(f); return b.toString('utf8') }
const head = (p, n) => { const f = fs.openSync(p, 'r'), b = Buffer.alloc(n), k = fs.readSync(f, b, 0, n, 0); fs.closeSync(f); return b.toString('utf8', 0, k) }
// CodeQL #1: parse the CLI's flag tokens once; never build a RegExp from a string.
const flags = (help, want) => { const listed = new Set(Array.from(String(help).matchAll(/(?:^|[\s,])(--[A-Za-z0-9][A-Za-z0-9-]*)(?=$|[\s,=<\[])/g), m => m[1])); const no = want.filter(f => !listed.has(f)); return no.length ? `it no longer lists ${no.join(', ')}` : '' }

;(async () => {
  const o = { at: Date.now(), online: !!req.online, claude: {}, codex: {}, grind: { have: req.version || '' }, checks, problem: '' }
  const cv = run(req.claude, ['--version']); o.claude.have = cv.ok ? ver(cv.text) : ''
  const xv = req.codex ? run(req.codex, ['--version']) : { ok: false }; o.codex.have = xv.ok ? xv.text.replace(/^codex-cli\s*/, '').split('\n')[0] : ''
  if (o.claude.have) {
    const help = run(req.claude, ['--help']).text
    check('Crew: safe agents', 'Comms › Crew', () => flags(help, ['--restricted', '--permission-mode', '--permission-prompts', '--strict-mcp-config', '--tools', '--allowedTools', '--no-session-persistence', '--output-format', '--model', '--effort', '--add-dir']))
    check('Questions from GRIND', 'Comms › Talk, Clear my plate', () => flags(help, ['--print', '--system-prompt', '--settings', '--tools']))
    check('Which tabs are open', 'every page', () => { const p = newest(path.join(req.home, 'sessions'), '.json'); if (!p) return null; const s = JSON.parse(fs.readFileSync(p)); const no = ['pid', 'sessionId', 'cwd', 'kind', 'status', 'entrypoint'].filter(k => !(k in s)); return no.length ? `the session file has no ${no.join(', ')}` : '' })
    // One odd chat (a program's own, or a tab that hasn't answered yet) says nothing: look at the last several, and only call it broken when all of them agree
    check('Tokens in chat logs', 'battle reports, Usage', () => {
      const want = ['input_tokens', 'output_tokens', 'cache_read_input_tokens', 'cache_creation_input_tokens']; let miss = null
      for (const p of latest(path.join(req.home, 'projects'), '.jsonl', 1, 8)) {
        const l = tail(p, 3e6).split('\n').filter(x => x.includes('"type":"assistant"') && x.includes('"usage"')).pop(); if (!l) continue
        let u; try { u = JSON.parse(l).message.usage } catch { continue }
        const no = want.filter(k => !(k in u)); if (!no.length) return ''; miss = miss || no
      }
      return miss ? `the log has no ${miss.join(', ')}` : null
    })
    check('MP, week and HP numbers', 'the bars', () => {
      const seen = [...latest(path.join(req.home, 'hud/party-window/tabs'), '.json', 0, 12), ...latest(path.join(req.home, 'hud/party-window/vitals'), '.json', 0, 6)].filter(p => Date.now() - fs.statSync(p).mtimeMs < 2 * 864e5)
      const talked = seen.map(p => { try { const j = JSON.parse(fs.readFileSync(p)); return j.vitals ? j.vitals : 'mp' in j ? j : j.lastTurnEndAt ? {} : null } catch { return null } }).filter(Boolean)
      return !talked.length ? null : talked.some(v => v.mp != null) ? '' : 'no tab that answered in the last two days sent its limits'
    })
  }
  if (o.codex.have) {
    const help = run(req.codex, ['exec', '--help']).text
    check('ChatGPT: questions and second opinions', 'Comms › Talk, Crew', () => flags(help, ['--ephemeral', '--skip-git-repo-check', '--sandbox', '--json', '--model', '--config']))
    check('ChatGPT\'s fights', 'its battle rooms', () => { const p = newest(path.join(req.codexHome, 'sessions'), '.jsonl', 3); if (!p) return null; const s = head(p, 400000).split('\n')[0]; const j = JSON.parse(s); return j.payload && 'source' in j.payload && j.payload.id ? '' : 'its session log starts differently now' })
  }
  if (req.online) {
    const bad = []
    try { o.claude.latest = (await get('https://registry.npmjs.org/@anthropic-ai/claude-code/latest')).version } catch (e) { bad.push('Claude Code\'s newest version: ' + e.message) }
    try {
      const md = await get('https://raw.githubusercontent.com/anthropics/claude-code/main/CHANGELOG.md', 'text')
      const from = ver(req.seen || o.claude.have)
      o.claude.notes = md.split(/^## /m).slice(1).map(x => ({ v: ver(x.split('\n')[0]), lines: x.split('\n').slice(1).filter(l => /^- /.test(l)).map(l => l.slice(2).trim()) })).filter(x => x.v && (newer(x.v, from) || x.v === from)).slice(0, 12)
    } catch (e) { bad.push('its change list: ' + e.message) }
    if (/^[\w.-]+\/[\w.-]+$/.test(req.repo || '')) try { const r = await get(`https://api.github.com/repos/${req.repo}/releases/latest`); o.grind.latest = String(r.tag_name || '').replace(/^v/, ''); o.grind.url = r.html_url; o.grind.notes = String(r.body || '').slice(0, 1500) } catch (e) { bad.push('GRIND\'s release page: ' + e.message) }
    o.problem = bad.join(' · ')
  }
  if (req.online) o.online_at = Date.now()
  else try { const was = JSON.parse(fs.readFileSync(req.out)); o.online_at = was.online_at || 0; for (const k of ['latest', 'notes']) if (was.claude && was.claude[k]) o.claude[k] = was.claude[k]; for (const k of ['latest', 'url', 'notes']) if (was.grind && was.grind[k]) o.grind[k] = was.grind[k] } catch {}   // an offline look keeps what the last online one found
  save(o)
})().catch(e => save({ at: Date.now(), claude: {}, codex: {}, grind: {}, checks, problem: e.message }))
