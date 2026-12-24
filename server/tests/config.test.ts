import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';

const H = mkdtempSync(join(tmpdir(), 'config-')), file = new URL('../lib/config.ts', import.meta.url).href;
function load(config: string | null) {
  const data = mkdtempSync(join(H, 'd-')); if (config !== null) writeFileSync(join(data, 'config.json'), config); const env: any = { HOME: H, PATH: process.env.PATH, DOCKET_DATA: data };
  const code = `const { CONFIG: c } = await import(${JSON.stringify(file)}), h = ${JSON.stringify(H)}, cut = (s) => s.replace(h, '~'); console.log(JSON.stringify({ logins: c.logins.map(cut), roots: c.roots.map(cut), skip: c.skip, never: ['Acme standup', 'x@ACME.example', 'a.b', 'aXb', 'Dentist', ''].filter((t) => c.never.test(t)), paths: ['/Code/home/x', '/Code/work/x', '/Code/homework/x', '/else/x'].map((p) => cut(c.loginFor(h + p))), words: ['', 'fix the work repo'].map((t) => cut(c.loginForWords(t))) }));`;
  const r = spawnSync(process.execPath, ['--input-type=module', '-e', code], { env, encoding: 'utf8' }); return { ok: r.status === 0, err: r.stderr, v: r.status === 0 ? JSON.parse(r.stdout) : null };
}
test('with no settings file, it reads one login and leaves nothing out', () => {
  const { v } = load(null); assert.deepEqual(v.logins, ['~/.claude']); assert.deepEqual(v.roots, ['~/Code', '~/Projects', '~/Developer']); assert.deepEqual(v.never, []);
});
test('your folders pick the login, and your words keep things out', () => {
  const { v } = load(JSON.stringify({ projects: [{ folder: '~/Code/home/', login: '~/.claude-home' }, { folder: '~/Code/work', login: '~/.claude' }], logins: ['~/.claude', '~/.claude-home'], login: '~/.claude-home', never: ['acme', 'a.b'] }));
  assert.deepEqual(v.paths, ['~/.claude-home', '~/.claude', '~/.claude', '~/.claude']); assert.deepEqual(v.words, ['~/.claude-home', '~/.claude']); assert.deepEqual(v.never, ['Acme standup', 'x@ACME.example', 'a.b']); assert.deepEqual(v.roots, ['~/Code/home', '~/Code/work']);
});
test('a login that is not on the list is never used', () => { const { v } = load(JSON.stringify({ projects: [{ folder: '~/Code/work', login: '~/.claude-secret' }], login: '~/.claude-secret' })); assert.deepEqual([...v.paths, ...v.words], Array(6).fill('~/.claude')); });
test('a broken settings file stops it, instead of reading what you left out', () => { for (const bad of ['{ "never": ["acme"', '[]', 'null', '{"never":"acme"}', '{"never":[""]}', '{"projects":["~/Code"]}']) { const r = load(bad); assert.equal(r.ok, false, bad); assert.match(r.err, /config\.json/); } });
