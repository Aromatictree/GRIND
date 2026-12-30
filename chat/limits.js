#!/usr/bin/env node
// Asks ChatGPT's own Codex tool how much of the plan is left, and writes it for GRIND (2026-12-24). Costs no tokens.
// Its session logs stopped carrying the numbers, so GRIND kept showing an old reading. Only the two percentages and
// their reset times are written; the account id in the answer is dropped.   node limits.js <codex.exe> <out.json>
const { spawn } = require('child_process');
const fs = require('fs');
const [codex, out] = process.argv.slice(2);
const c = spawn(codex, ['app-server'], { stdio: ['pipe', 'pipe', 'ignore'], windowsHide: true });
const end = code => { try { c.kill(); } catch {} process.exit(code); };
const say = o => c.stdin.write(JSON.stringify(o) + '\n');
let b = '';
c.on('error', () => end(1));
c.on('exit', () => end(1));
c.stdin.on('error', () => {});
c.stdout.on('data', d => {
  b += d;
  for (let i; (i = b.indexOf('\n')) >= 0;) {
    let j;
    try { j = JSON.parse(b.slice(0, i)); } catch { j = {}; }
    b = b.slice(i + 1);
    if (j.id === 1) { say({ method: 'initialized' }); say({ id: 2, method: 'account/rateLimits/read' }); }
    if (j.id === 2) {
      const r = j.result && j.result.rateLimits, o = { at: Date.now() };
      for (const w of r ? [r.primary, r.secondary] : []) {
        if (!w || typeof w.usedPercent !== 'number') continue;
        const k = w.windowDurationMins >= 1440 ? 'wk' : 'mp';
        o[k] = Math.max(0, Math.min(100, 100 - w.usedPercent));
        o[k + '_reset'] = (w.resetsAt || 0) * 1000;
      }
      if (!('mp' in o) && !('wk' in o)) end(1);
      fs.writeFileSync(out + '.tmp', JSON.stringify(o));
      fs.renameSync(out + '.tmp', out);
      end(0);
    }
  }
});
say({ id: 1, method: 'initialize', params: { clientInfo: { name: 'grind', title: 'GRIND', version: '1' } } });
setTimeout(() => end(1), 25000);
