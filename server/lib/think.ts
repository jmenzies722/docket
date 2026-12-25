import { spawn, type ChildProcess } from 'node:child_process';
import { mkdirSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';

const squash = (s: unknown) => String(s ?? '').replace(/\s+/g, ' ').trim();
/** A bare place to run Claude in: an empty folder, and none of this Mac's other settings or keys. */
export function place(dir: string, login: string) {
  const cwd = join(dir, 'plan'); mkdirSync(cwd, { recursive: true, mode: 0o700 }); const env: Record<string, string> = { SHELL: '/bin/bash' };
  for (const k of ['PATH', 'HOME', 'USER', 'LOGNAME', 'LANG', 'TMPDIR']) if (process.env[k]) env[k] = process.env[k]!; if (login !== join(homedir(), '.claude')) env.CLAUDE_CONFIG_DIR = login; return { cwd, env };
}
/** Ask Claude one question and get one answer in a fixed shape. It has no tools at all: it can't read files, open the web or change anything, so what it's told goes nowhere else. */
export function think(q: { dir: string; login: string; rules: string; schema: object; say: string; /** A small question: a lighter model that answers sooner. */ quick?: boolean }): { process: ChildProcess; answer: Promise<{ out?: any; why: string }> } {
  const { cwd, env } = place(q.dir, q.login);
  const p = spawn('claude', ['-p', ...(q.quick ? ['--model', 'sonnet', '--effort', 'low'] : []), '--output-format', 'json', '--no-session-persistence', '--strict-mcp-config', '--setting-sources', 'project', '--settings', '{"disableAllHooks":true}', '--system-prompt', q.rules, '--json-schema', JSON.stringify(q.schema), '--tools', ''], { cwd, env, stdio: ['pipe', 'pipe', 'pipe'] });
  let out = '', err = ''; p.stdin.on('error', () => {}); p.stdin.end(q.say); p.stdout.on('data', (d) => { out += d; }); p.stderr.on('data', (d) => { err = (err + d).slice(-1000); }); const timer = setTimeout(() => p.kill('SIGTERM'), 4 * 60_000);
  return { process: p, answer: new Promise((ok) => {
    p.on('error', (e) => { err = e.message; done(); }); p.on('close', () => done());
    function done() {
      clearTimeout(timer); let r: any = null; try { const j = JSON.parse(out); r = Array.isArray(j) ? j.findLast((x: any) => x.type === 'result') : j; } catch { /* said below */ }
      ok(!r?.is_error && r?.structured_output ? { out: r.structured_output, why: '' } : { why: /ENOENT/.test(err) ? "Claude Code isn't installed where Docket can find it" : squash(r?.result || err || "Claude didn't answer").slice(0, 200) });
    }
  }) };
}
