#!/usr/bin/env node
// GRIND Comms: asks one AI one question and writes the answer to a file (2026-12-24).
// node ask.js <request.json>   request: {ai, prompt, out, model, claude, codex, settings, cwd}
// Chat only: Claude gets no tools and no MCP servers, ChatGPT runs read-only. Nothing is saved to either app's chat list.
// GRIND puts <out>.stop beside the answer file to cancel.
const { spawn } = require('child_process');
const fs = require('fs');
const req = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
// Claude Code from npm can be a script instead of a program: that one is started with this same Node
const viaNode = x => /\.[cm]?js$/i.test(x || '');
const t0 = Date.now();
let done = false;
function finish(o) {
  if (done) return;
  done = true;
  o.ms = Date.now() - t0;
  fs.writeFileSync(req.out + '.tmp', JSON.stringify(o));
  fs.renameSync(req.out + '.tmp', req.out);
  process.exit(0);
}
fs.mkdirSync(req.cwd, { recursive: true });
let cmd, args;
if (req.ai === 'claude') {
  cmd = req.claude;
  args = ['-p', '--no-session-persistence', '--tools', '', '--strict-mcp-config', '--output-format', 'json', '--model', req.model || 'sonnet'];
  if (req.system) args.push('--system-prompt', req.system);
  if (req.settings && fs.existsSync(req.settings)) args.push('--settings', req.settings);
  if (viaNode(cmd)) { args.unshift(cmd); cmd = process.execPath; }
} else {
  cmd = req.codex;
  args = ['exec', '--ephemeral', '--skip-git-repo-check', '-s', 'read-only', '--json', '-'];
}
const p = spawn(cmd, args, { cwd: req.cwd, windowsHide: true, stdio: ['pipe', 'pipe', 'pipe'] });
let out = '', err = '';
p.on('error', e => finish({ ok: false, error: e.code === 'ENOENT' ? 'not found: ' + cmd : e.message }));
p.stdout.on('data', d => { out += d; });
p.stderr.on('data', d => { err = (err + d).slice(-3000); });
p.stdin.on('error', () => {});
p.stdin.end((req.ai === 'claude' || !req.system ? '' : req.system + '\n\n') + req.prompt);
const stop = setInterval(() => {
  const late = Date.now() - t0 > 300000;
  if (late || fs.existsSync(req.out + '.stop')) {
    clearInterval(stop);
    p.kill();
    finish({ ok: false, error: late ? 'no answer after 5 minutes' : 'cancelled' });
  }
}, 400);
p.on('close', code => {
  try {
    if (req.ai === 'claude') {
      const j = JSON.parse(out.trim().split('\n').pop());
      const u = j.usage || {};
      if (j.is_error) return finish({ ok: false, error: String(j.result || 'error').slice(0, 400) });
      return finish({ ok: true, text: j.result, in: (u.input_tokens || 0) + (u.cache_creation_input_tokens || 0), re: u.cache_read_input_tokens || 0, out: u.output_tokens || 0 });
    }
    let text = '', u = {}, bad = '';
    for (const l of out.split('\n')) {
      if (!l.startsWith('{')) continue;
      const j = JSON.parse(l);
      if (j.type === 'item.completed' && j.item && j.item.type === 'agent_message') text = j.item.text;
      if (j.type === 'turn.completed') u = j.usage || {};
      if (j.type === 'turn.failed' || j.type === 'error') bad = (j.error && j.error.message) || j.message || 'error';
    }
    if (text) return finish({ ok: true, text, in: (u.input_tokens || 0) - (u.cached_input_tokens || 0), re: u.cached_input_tokens || 0, out: u.output_tokens || 0 });
    finish({ ok: false, error: (bad || err || 'no answer (code ' + code + ')').slice(-400) });
  } catch (e) {
    finish({ ok: false, error: ((err || out || e.message) + '').trim().slice(-400) });
  }
});
